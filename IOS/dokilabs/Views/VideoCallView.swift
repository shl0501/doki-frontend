import AVFoundation
import StoreKit
import SwiftUI

@MainActor
private enum RecentCallAffinity {
    static var callID: Int?
    static var value: ConversationStreamEvent.AssessmentReady.Affinity?

    static func remember(_ affinity: ConversationStreamEvent.AssessmentReady.Affinity, for id: Int) {
        callID = id
        value = affinity
    }

    static func affinity(for id: Int) -> ConversationStreamEvent.AssessmentReady.Affinity? {
        callID == id ? value : nil
    }
}

struct VideoCallView: View {
    @Environment(AuthManager.self) private var authManager
    private enum CallRecovery: Equatable {
        case start
        case finish
    }

    let character: Character
    /// 통화를 시작할 때 정해진 관계 단계. 여자친구는 통화 중에 바꿀 수 있어서
    /// 이건 '시작값'일 뿐이다 — 지금 도는 단계는 `activeStage` 를 봐야 한다.
    var stage: CallStage? = nil
    /// 연결 화면이 이미 연 음성 회선. 없으면 이 화면이 새로 만든다.
    var sharedVoice: CallVoiceSession? = nil
    /// 모닝콜 수락 API가 이미 만든 통화. 다시 시작 API를 호출하지 않는다.
    var initialCallID: Int? = nil
    let onBack: () -> Void
    /// 결과 화면에서 프로필로 건너뛸 때 쓴다.
    var onProfile: () -> Void = {}
    /// 미션 성공 연출 뒤 새로 열린 단계를 보여 주러 선택 화면으로 돌아갈 때 쓴다.
    var onNextStage: (CallStage) -> Void = { _ in }

    /// 통화 중에 갈아입은 단계. nil 이면 아직 시작값 그대로다.
    @State private var liveStage: CallStage?
    /// 지금 실제로 도는 단계.
    private var activeStage: CallStage? { liveStage ?? stage }

    /// 성공 정산 뒤 새로 받은 서버 카탈로그가 알려 준 다음 단계.
    @State private var nextStageAfterSuccess: CallStage?
    /// 재도전 뒤 늦게 끝난 이전 카탈로그 조회가 다음 단계를 되살리지 못하게 한다.
    @State private var nextStageRefreshGeneration = 0
    /// 갈아입을 수 있는 단계들(서버가 세트 있는 것만 골라 준다)과 그 미리보기.
    /// 통화 중에 고를 수 있는 단계들. 이름·잠금까지 서버가 준다.
    @State private var wardrobe: [CallStageOption] = []
    @State private var wardrobeCatalog: CallStageCatalog?
    @State private var showWardrobe = false
    /// 갈아입는 중 — 새 세트를 받아 오는 동안 잠깐 덮는다.
    @State private var changing = false

    @State private var messages: [ChatMessage] = []
    /// chat-svc가 확정해 종단 뒤 보내는 현재 스테이지 공략도. 앱은 계산하지 않고 그대로 그린다.
    @State private var affinity: ConversationStreamEvent.AssessmentReady.Affinity?
    @State private var affinityDelta: Int?
    @State private var affinityDeltaTask: Task<Void, Never>?
    @State private var provisionalSubtitle: String?
    /// 스트리밍 중인 캐릭터 대사와 이번 턴이 붙인 임시 메시지 ID를 함께 추적한다.
    @State private var subtitleTurn = DialogueSubtitleTurn()
    /// 펼치기에서 보여 줄 현재 사용자 발화와 이어지는 캐릭터 문장 버블들.
    @State private var replyHistory = DialogueTurnHistory()
    /// 통화 중 나눈 대화 전체를 여는 시트.
    @State private var showTranscript = false
    /// 이번 턴의 말을 카드로 펼쳐 보는 중인지. 화살표로 여닫는다.
    @State private var isTurnHistoryExpanded = false
    /// 펼친 자막이 맨 아래에 붙어 있는지. 위로 올려 읽는 중이면 false 다.
    @State private var subtitleAtBottom = true
    /// 전체 대화 시트가 맨 아래에 붙어 있는지. 새 자막이 들어올 때 마지막 대사를
    /// 보고 있던 경우에만 자동으로 따라간다.
    @State private var transcriptAtBottom = true
    /// 서버 응답이 끝났더라도 화면에 남은 문장을 아직 순서대로 보여 주는 중일 수 있다.
    @State private var subtitlePresenting = false
    @State private var input = ""
    @State private var muted = false
    @State private var showChatLog = true
    /// 지금 말하는 중인가. 마이크 버튼이 이 값을 켜고 끈다.
    ///
    /// 받아쓰기는 **이미 서 있는 통화 회선**으로 간다 — 앱이 마이크 트랙을 실어
    /// 보내면 게이트웨이가 받아쓰고, 글자가 ctrl 채널로 돌아온다. 업로드도 새
    /// 연결도 없다. iOS 의 SFSpeechRecognizer 를 쓰지 않으므로 안드로이드도
    /// 같은 경로를 탄다.
    @State private var isDictating = false
    /// 말이 시작되고 끝나는 때를 스스로 보는 판정기. 받아쓰기 구간을 여닫는
    /// 손가락을 대신한다 — 마이크 버튼은 이제 음소거다.
    @StateObject private var gate = VoiceGate()
    /// 받아쓴 글. **입력창과 따로 둔다.**
    ///
    /// 예전에는 입력창에 바로 이어 붙였다. 그러면 잘못 인식됐을 때 다시 하기가
    /// 안 된다 — 다시 누르면 틀린 글 뒤에 또 붙어서, 지우고 시작해야 했다.
    /// 따로 두면 몇 번을 다시 하든 이 값만 갈리고 입력창은 그대로다.
    @State private var dictated = ""
    @State private var dictationCountdown: Int?
    @State private var dictationSendTask: Task<Void, Never>?
    @State private var queuedResponses: [CallSessionQueueItem] = []
    @State private var pendingResponses: [UUID: PendingCallResponse] = [:]
    // 서버 통화 클립(ADR-0014). idle 은 현재 무드 풀만 플레이어에 넘긴다.
    @State private var callClips: CallClips?
    @State private var mood = "good"
    /// 이번 턴 클립이 손에 들어온 시각. 여기서부터 화면에 뜨기까지가 얼마인지 잰다.
    @State private var clipReadyAt: Date?
    /// 이번 턴에 사용자가 한 말. 클립을 고를 때 캐릭터 대사와 함께 넘긴다.
    @State private var lastUserMessage = ""
    /// 이번 턴을 보낸 시각. 소리가 처음 나오기까지 몇 초 걸렸는지 재려고 든다.
    /// 첫 소리를 알리고 나면 비운다 — 한 턴에 한 번만 남긴다.
    @State private var turnSentAt: Date?
    // 캐시에 새 파일이 떨어질 때마다 올려 로컬 URL로 갈아끼우게 만드는 트리거.
    @State private var cacheGeneration = 0
    // 응답 영상(reaction -> speaking -> followup)이 도는 동안 참. 이때는 전송을 막는다.
    @State private var isResponsePlaying = false
    // 전환 순간 검은 화면 대신 깔아 둘 캐릭터 사진.
    @State private var posterURL: URL?
    /// 립싱크 세그먼트를 AVPlayer 에 먹이는 로컬 HLS 주소. 세트가 없으면 nil 이고
    /// 예전처럼 통짜 클립을 튼다.
    @State private var lipTicker: Task<Void, Never>?
    /// 이번 턴에 말하기 뒤로 붙일 행동 클립. 답변이 오는 즉시 서버가 골라 준다.
    @State private var followupURL: URL?
    /// 지금 화면에 트는 행동 클립. nil 이면 대기 링이 보인다.
    @State private var playingFollowup: URL?
    /// 원격 오버레이가 직접 스트리밍하는 동안 배경 캐시 다운로드를 멈춰 둔 상태.
    @State private var overlayOwnsBandwidth = false
    /// 링의 재생 위치와 그걸 읽은 시각. 첫 프레임으로 돌아오는 순간을 계산하는 데 쓴다.
    @State private var lipTime: TimeInterval = 0
    @State private var lipTimeAt = Date()
    /// 행동 클립을 틀기 시작한 시각. 끝난 뒤 링 기준점을 그만큼 미는 데 쓴다.
    @State private var followupStartedAt: Date?
    /// 지금(또는 예약된) 클립의 구간 재생. 말하기 클립만 쓴다 — 가운데 6초.
    @State private var followupRange: (start: Double, seconds: Double)?
    /// 클립 재생 배속. 10초짜리 감정 클립이 늘어져 보여서 빠르게 튼다.
    /// 대기(idle)·발화(speaking)는 여기 해당 없음 — 그 둘은 원속도다
    /// (`LoopingVideoPlayerView.PlaybackRate` 와 같은 규칙).
    private static let clipRate: Float = 1.4
    /// 지금 클립에 적용할 배속. 말하기 클립은 입 모양이 소리와 맞아야 해 원속도로 둔다.
    @State private var followupRate: Float = 1.4
    /// 서버 app_config(call.video_rate)가 이 캐릭터에 정한 배속. nil 이면 위 상수 규칙 그대로.
    /// 지금 도는 단계(activeStage)를 넘긴다 — 통화 중 갈아입으면 그 단계 값으로 바뀐다.
    private var configuredVideoRate: Float? {
        CallVideoRate.current(characterID: character.id, stage: activeStage?.index)
    }
    /// 감정·행동 클립 배속. 서버 값이 있으면 그것, 없으면 clipRate.
    private var effectiveClipRate: Float { configuredVideoRate ?? Self.clipRate }
    /// 재생이 끝나면 idle 을 이 무드로 잇는다. 좋은 클립 뒤엔 좋은 idle.
    @State private var followupMood: String?
    /// 곰곰히 클립을 번갈아 쓰기 위한 커서. 지금은 클립이 하나뿐이라 늘 같은 것이
    /// 나오지만, `thinking_bad` 가 등록되면 이 값만으로 교차가 시작된다.
    /// 지금 오버레이가 "기다리는 중" 클립인가. 새 턴이 와도 이건 지우지 않는다 —
    /// 답(2.5초)과 행동 선택(1초)이 따로 도착하는데, 답에서 지우면 그 1초 동안
    /// 대기 영상이 보였다가 다시 클립으로 넘어가 두 번 튄다.
    @State private var thinkingActive = false
    /// 이번 턴을 스트리밍으로 받아 화면·음성에 이미 썼는가. 폴백 여부를 이걸로 가른다.
    @State private var streamedThisTurn = false
    /// 음성 발송을 한 줄로 세운다. 겹쳐 보내면 순서가 뒤섞인다.
    @State private var speechChain: Task<Void, Never>?
    /// 이 턴의 문장을 전부 보냈는가. 말하는 영상을 끊는 기준이다.
    @State private var speechDispatchDone = false
    /// 지금 자막을 흘리고 있는 페이서. 새 턴이 시작되면 재운다.
    @State private var activePacer: StreamTextPacer?
    /// 이만큼 조용해야 말이 끝난 것으로 본다. 문장 사이 틈(실측 0.1초)보다
    /// 넉넉해야 하고, 너무 길면 입만 움직이는 구간이 늘어난다.
    private static let speechGapTolerance: TimeInterval = 0.8
    /// 지금 오버레이가 어떤 갈래인가 — speaking 만 TTS 종료에 맞춰 끊는다.
    @State private var followupKind: String?
    /// 지금 턴의 번호. 새 답변이 올 때마다 올라간다.
    ///
    /// 클립 선택·다운로드에 1~2초 걸리는데 그 사이 사용자가 다음 메시지를 보내면
    /// 지난 턴의 클립이 뒤늦게 화면에 얹힌다. 세대가 다르면 그냥 버린다.
    @State private var turnSeq = 0
    /// 첫 오프닝을 기다리는 사이 사용자가 먼저 보내면 이전 오프닝 효과를 버린다.
    @State private var openingGeneration = DialogueGeneration()
    @State private var openingTask: Task<Void, Never>?
    /// 첫 인사 스트림은 화면 task 재생성·재연결에도 통화당 한 번만 요청한다.
    /// `messages.isEmpty`만 보면 첫 응답이 화면에 반영되기 전 중복 요청이 통과한다.
    @State private var openingStarted = false
    /// 이번 턴에 이미 행동을 고른 발화. 한 대화에 하나만 고른다.
    ///
    /// applyPlayback 이 한 턴에 두 번 불리는 경우가 있어(재시도·화면 갱신) 같은
    /// 발화로 선택이 두 번 나갔다. 그러면 클립이 연달아 두 개 뜬다.
    @State private var pickedFor: String?
    /// 한 통화의 턴 제한. 남은 턴이 줄어드는 게 고백 타이밍의 긴장을 만든다.
    /// 매번 서버 설정을 다시 읽는다 — static let 이면 처음 읽은 값에 굳는다.
    private static var maxTurns: Int { CallMission.turnLimit }
    /// 자막이 자랄 수 있는 최대 줄 수. 더 길어지면 앞이 밀려 나간다.
    private static let subtitleMaxLines = 4
    /// 내가 보낸 메시지 수 = 소모한 턴.
    private var usedTurns: Int { messages.filter(\.fromMe).count }
    private var remainingTurns: Int { max(Self.maxTurns - usedTurns, 0) }

    /// 말하는 영상을 재생할지. 서버 app_config(call.play_speaking_clip), 없으면 false.
    /// 끄면 reaction -> followup 만 돌고 발화 구간은 대기 영상이 이어진다.
    /// 답변 말풍선은 영상과 무관하게 붙으므로 대화 자체는 그대로 된다.
    ///
    /// 주의: 지금 재생 경로(pickFollowupClip)는 이 값을 보지 않는다 — 예전 상수 때부터
    /// 읽는 곳이 없었다. 여기에 물리면 서버가 "false" 를 줄 때 말하기 클립이 멈추므로
    /// 동작을 바꾸지 않으려고 연결하지 않았다.
    private static var playsSpeakingClip: Bool { RemoteConfig.bool("call.play_speaking_clip", fallback: false) }

    /// 이번 통화에서 이미 고백했는지. 한 통화에 한 번만 시도할 수 있다.
    @State private var didConfess = false
    @State private var showConfessConfirm = false
    /// 10턴을 다 썼다. 마지막 고백을 사용자에게 요청한다.
    @State private var showWrapUpConfirm = false
    /// 미션 통화의 뒤로가기 확인. 나가면 이번 판이 끝나므로 한 번 묻는다.
    /// 여자친구 자유 통화는 확인창 없이 바로 끊는다.
    /// 나갔던 판으로 돌아왔다(서버 `resumed`). 첫 마디를 다시 청하지 않는다 — 서버도 409 로 막는다.
    @State private var resumingCall = false
    /// 이어온 판이 더 받을 수 없다(남은 턴 0·RESOLVING·이미 닫힘). 입력을 닫고 고백만 남긴다.
    @State private var runClosed = false
    /// 서버에 기록 중인 통화. 끝낼 때 이 id 로 성패를 보낸다.
    @State private var callID: Int?
    @State private var hasUsedInitialCall = false
    /// 통화 결과. 턴을 다 쓰거나 고백하면 서버 판정을 받아 재생한다.
    @State private var result: CallResult?
    /// 서버가 준 결말 영상. 캐릭터·단계마다 다르므로 번들 영상보다 이쪽이 우선이다.
    @State private var resultVideoURL: URL?
    /// 판정을 받는 중. 답이 오기 전에 두 번 끝내지 않게 잠근다.
    @State private var finishing = false
    /// 턴을 다 쓰고 결과를 부르러 가는 중. 그 사이를 덮는 화면을 띄운다.
    @State private var wrappingUp = false
    /// 게스트를 막아 세운 지점. 값이 있으면 가입 안내를 덮는다.
    @State private var guestBlock: GuestBlock?
    /// 게스트가 고백을 눌렀다. 이건 덮지 않고 물어만 본다.
    @State private var showGuestConfessPrompt = false
    /// 시작 또는 종료 실패 뒤 같은 작업을 다시 실행하기 위한 상태.
    @State private var callRecovery: CallRecovery?

    // MARK: 통화 크레딧
    /// 여자친구 통화의 이용권. 시작 응답·tick 이 채운다. 과금이 없는 통화는 nil.
    @State private var billing: CallBilling?
    /// 다음 1분을 미리 사는 순환. 통화 하나에 하나만 돈다.
    @State private var billingTask: Task<Void, Never>?
    /// 크레딧 때문에 막아 세운 지점. 값이 있으면 충전 안내를 덮고 입력·응답을 전부 막는다.
    @State private var creditBlock: CreditBlock?
    @State private var showCallRecharge = false
    /// 막에서 다시 확인하는 중(tick·통화 시작).
    @State private var creditRetrying = false
    /// 다시 확인했지만 여전히 모자라거나 서버에 닿지 못했다.
    @State private var creditRetryNotice: String?
    /// 보내는 중인 턴. 크레딧이 떨어지면 받던 답을 화면에 더 쓰지 않게 끊는다.
    @State private var sendTask: Task<Void, Never>?
    /// 계정 언어로는 이 캐릭터 목소리가 없어 통화를 열지 못했다(409). 언어를 바꾸게 한다.
    @State private var voiceLanguageBlock: VoiceLanguageBlock?

    private struct VoiceLanguageBlock: Equatable {
        let locale: String
        let available: [String]
    }

    /// 크레딧이 모자라 더 나아가지 못하는 지점.
    private enum CreditBlock: Equatable {
        /// 통화를 열지 못했다(402). 새 통화 행은 만들어지지 않았다.
        case start(InsufficientCreditError)
        /// 여자친구 통화 중 다음 1분을 사지 못했다.
        case exhausted
    }

    /// 게스트가 더 나아가지 못하는 지점.
    ///
    /// 둘 다 "가입하면 이어서 할 수 있다"로 끝나지만 어디서 멈췄는지에 따라 할 말이
    /// 다르다. 이번 통화에서 말을 다 쓴 사람에게 "통화를 다 썼다"고 하면 방금 무슨 일이
    /// 있었는지와 이어지지 않는다.
    private enum GuestBlock: Identifiable {
        /// 서버가 통화 횟수로 막았다.
        case calls(Int)
        /// 체험으로 나눌 수 있는 말을 다 썼다.
        case turns(Int)

        var id: String {
            switch self {
            case .calls(let n): "calls-\(n)"
            case .turns(let n): "turns-\(n)"
            }
        }
    }

    /// 게스트가 체험 분량을 다 썼는가.
    private var guestTurnsSpent: Bool {
        authManager.isGuest && GuestCallGate.exhausted
    }

    /// 고백은 통화 중이면 언제든 누를 수 있다.
    ///
    /// 예전에는 턴을 쌓아야(game.confess_after_turns) 열렸는데, 잠긴 이유가 화면에
    /// 드러나지 않아 "왜 안 눌리지" 로만 읽혔다. 몇 마디 만에 고백해서 실패하는 것도
    /// 이 판의 선택이므로 막지 않는다.
    ///
    /// 남는 조건은 **누르면 사고가 나는 자리**뿐이다 — 세션이 아직 없거나(callID),
    /// 이미 고백했거나, 보내는 중이거나, 판정이 도는 중. 여자친구는 고백할 게 없다.
    private var canConfess: Bool {
        !RelationshipStage.isGirlfriend(character.id)
            && callID != nil
            && !finishing
            && !didConfess
            && !isSending
            && !subtitlePresenting
    }
    @State private var speechPlayer: AVPlayer?
    /// 음성을 WebRTC 로 받는 회선. 통화 한 번에 하나.
    ///
    /// client_id 는 세션보다 오래 살아야 해서 앱이 만든다 — 망이 끊겨 WebRTC 세션이
    /// 갈려도 서버는 이 값으로 같은 회선을 찾는다.
    /// 이 화면이 만드는 예비 회선. 연결 화면을 안 거치고 들어온 경로에서만 쓴다.
    @StateObject private var ownVoice = CallVoiceSession.make(clientID: "call-\(UUID().uuidString.prefix(8))")
    /// 실제로 쓰는 회선. 연결 화면이 이미 열어 둔 게 있으면 그걸 이어받는다 —
    /// 첫 마디 요청에 `ttsClientId` 가 실리려면 그때 회선이 이미 서 있어야 한다.
    private var voice: CallVoiceSession { sharedVoice ?? ownVoice }
    @State private var isSending = false
    /// 캐릭터가 먼저 건넨 한마디의 토큰. 다음 발화에 asides 로 실어 답이 그 말을 알게 한다.
    @State private var pendingAsides: [String] = []
    @State private var errorMessage: String?
    @State private var nextMessageID = 1
    /// 확정된 캐릭터 턴 뒤에만 보이는 다음 답변 후보. 누르면 입력창만 채운다.
    @State private var showMicrophoneSettings = false
    @State private var repliesExpanded = false
    @State private var repliesLoading = false
    @State private var replyTurnID: String?
    @State private var replySuggestions: [ReplySuggestionItem] = []
    @State private var replySuggestionTask: Task<Void, Never>?
    @State private var replySuggestionGeneration = 0
    // 캐릭터 고유 행동(버튼으로 즉시 발동). 채팅/TTS 없이 영상만 재생.
    @State private var actions: [CallAction] = []
    @State private var showActions = false
    @State private var selectedActionCategory: String = CallActionCategory.all.first?.id ?? "aegyo"
    @State private var pendingActionPurchase: CallAction?
    @State private var actionAccessMessage: String?
    /// 특별행동 해금이 크레딧 부족으로 막혔다. 충전이 열려 있으면 그 자리에서 충전으로 보낸다.
    @State private var actionCreditShort = false
    /// 여자친구가 되기 전이라 특별행동 시트가 통째로 잠겼다(서버 `locked_reason`).
    @State private var actionsGirlfriendLocked = false
    @State private var showActionRecharge = false
    @State private var purchasingAction = false
    /// 입력창 포커스. 대화 로그를 누르면 여기로 옮겨 키보드를 올린다.
    @FocusState private var inputFocused: Bool

    // MARK: 카메라 관찰 (폰 안에서만)
    /// 전면 카메라로 표정·손짓을 폰 안에서 읽는다. 기본은 꺼짐 — 사용자가 직접 켠다.
    @StateObject private var camera = CallCameraObserver()
    /// 첫 안내("폰 안에서만 읽어요")를 한 번 보고 켰는가.
    @AppStorage("callCamera.onDeviceNoticeAccepted") private var cameraNoticeAccepted = false
    @State private var showCameraNotice = false
    @State private var showCameraDenied = false
    @State private var showCameraUnavailable = false
    /// 셀프 뷰가 붙은 모서리와 크기. 끌어서 옮기면 가까운 모서리에 붙는다.
    @State private var selfViewCorner: SelfViewCorner = .topTrailing
    @State private var selfViewLarge = false
    @State private var selfViewDrag: CGSize = .zero
    /// 관찰 진단 표시(시험용). 자물쇠 표시를 길게 누르면 켜고 끈다.
    @State private var observationDebugVisible = false
    /// 셀프 뷰가 피해야 할 위·아래 영역(헤더, 자막·입력창 묶음)의 높이.
    @State private var headerChromeHeight: CGFloat = 0
    @State private var bottomChromeHeight: CGFloat = 0
    /// 호감도 게이지 자리. 헤더와 아래 묶음 사이 빈 칸 안에서의 비율(0…1)이라 화면 크기가 달라도 같은 곳에 선다.
    /// 기기에 남겨 다음 통화에서도 사용자가 둔 자리에 선다. 기본은 헤더 바로 아래 가운데.
    @AppStorage("callAffinityMeter.x") private var affinityMeterX = 0.5
    @AppStorage("callAffinityMeter.y") private var affinityMeterY = 0.0
    @State private var affinityMeterDrag: CGSize = .zero
    @State private var affinityMeterSize = CGSize(width: Self.affinityMeterWidth, height: 40)

    enum SelfViewCorner {
        case topLeading, topTrailing, bottomLeading, bottomTrailing
    }

    /// 실서비스 API를 정산하지 않고 고백부터 해금까지 한 호흡으로 녹화하는 DEBUG 전용 경로.
    private var isConfessionSuccessDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["DOKILABS_DEBUG_SCREEN"] == "call-confession-success"
        #else
        false
        #endif
    }

    var body: some View {
        withCreditLifecycle(withCameraLifecycle(ZStack {
            videoBackground
                .ignoresSafeArea()

            // 상단 헤더 가독성용 그라데이션만 남긴다. 하단은 어둡게 덮지 않는다.
            LinearGradient(
                colors: [.black.opacity(0.45), .clear],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()

            // 입력 중에 바깥을 누르면 키보드를 내린다. 상시 탭 제스처를 배경에 깔면
            // 다른 버튼과 경합하므로, 키보드가 떠 있는 동안에만 얇은 막을 하나 덮는다.
            if inputFocused {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { inputFocused = false }
            }

            // 턴을 다 쓴 뒤 결과가 나오기까지 덮는 층.
            //
            // `fullScreenCover` 를 하나 더 붙였더니 결과 화면과 서로 밀어내며 깜빡였다 —
            // 같은 뷰에 같은 방식의 표시를 둘 걸면 SwiftUI 가 하나만 세운다.
            // 여기서는 그냥 위에 덮는다. 결과가 준비되면 걷힌다.
            if wrappingUp {
                wrapUpScreen
                    .transition(.opacity)
                    .zIndex(10)
            }

            // 게스트 체험 끝. 통화 화면 위에 덮는다 — 뒤에서 대기 영상이 계속 돌면
            // 통화가 되는 줄 알고 기다리게 된다.
            if let block = guestBlock {
                guestWall(block)
                    .transition(.opacity)
                    .zIndex(11)
            }

            // 크레딧이 떨어졌다. 통화 화면은 뒤에 두되 아무것도 받지 않는다 —
            // 막을 걷는 길은 충전 뒤 다시 확인하는 것과 통화를 끝내는 것뿐이다.
            if let block = creditBlock {
                creditWall(block)
                    .transition(.opacity)
                    .zIndex(12)
            }

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerChromeHeight = $0 }

                Spacer()

                VStack(spacing: 0) {
                if showChatLog {
                    chatLogSection
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 받아쓰기 중간 결과는 통화 화면을 가리지 않는다.
                // STT는 최종 문장만 기존 전송 경로로 넘기고, 디버그 로그에서만 상태를 확인한다.

                #if DEBUG
                if ProcessInfo.processInfo.environment["DOKILABS_MIC_DIAGNOSTICS"] == "1" {
                // 명시적으로 요청한 진단 실행에서만 표시한다.
                micDiagnosticsLine
                }
                #endif

                HStack(spacing: 8) {
                    stageHint
                    microphoneStatus
                    cameraToggle
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                replySuggestionBar

                inputBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 0)
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { bottomChromeHeight = $0 }
            }

            // 호감도 게이지·내 카메라 화면·관찰 디버그. body 의 ZStack 이 길어 타입 검사가
            // 시간 안에 끝나지 않아 한 층으로 묶었다(순서는 그대로: 게이지 < 카메라 < 디버그).
            floatingLayers
                .zIndex(4)

            // 응답을 기다리는 동안 스피너를 띄우지 않는다. 대기 영상이 이미 돌고 있어서
            // 화면이 멈춘 것처럼 보이지 않는데, 그 위에 스피너를 덮으면 오히려 통화가
            // 끊긴 것처럼 읽힌다. 입력 잠금(inputBar 의 disabled)만으로 충분하다.
        }))
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: showChatLog)
        .animation(.easeOut(duration: 0.18), value: inputFocused)
        .overlay {
            if showWrapUpConfirm {
                WrapUpConfirmOverlay(
                    onConfirm: {
                        showWrapUpConfirm = false
                        confess()
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .onChange(of: muted) { _, isMuted in
            speechPlayer?.isMuted = isMuted
        }
        // 게이트웨이가 받아쓴 글자를 ctrl 채널로 보낸다. 말하는 동안 자라는
        // 중간 결과를 입력창에 그대로 비춘다 — 끝난 뒤에 한 번에 채우면 그동안
        // 화면에 아무 반응이 없어 고장으로 읽힌다.
        .task {
            voice.onTranscript = { said, isFinal, review in
                // 크레딧이 떨어진 뒤 늦게 도착한 인식 결과로 턴을 보내지 않는다.
                guard creditBlock == nil else { return }
                // 자라는 중이든 확정이든 같은 자리에 쓴다. 입력창은 건드리지 않는다 —
                // 손으로 치던 글이 인식 결과에 덮이면 안 된다.
                if isFinal || !said.isEmpty { dictated = said }
                guard isFinal else { return }
                isDictating = false
                if review {
                    // 의심스러운 전사는 입력창에서 확인할 수 있게 두고 턴을 쓰지 않는다.
                    appendDictation()
                    return
                }
                // 최종 자막이 도착하면 즉시 기존 메시지 전송 경로로 넘긴다.
                // 예전에는 여기서 2초 카운트다운을 한 번 더 기다려 체감 지연이 컸다.
                autoSendDictation()
            }
            voice.onTranscriptError = { message in
                // 계속 열고 닫으며 실패 요청을 반복하지 않는다. 사용자가 확인한 뒤
                // 다음 통화에서 다시 시작하게 하고, 원인은 화면에 분명히 보여 준다.
                gate.stop()
                isDictating = false
                dictated = ""
                errorMessage = message
            }
        }
        .onDisappear {
            hideReplySuggestions()
            billingTask?.cancel()
            billingTask = nil
            sendTask?.cancel()
            sendTask = nil
            affinityDeltaTask?.cancel()
            affinityDeltaTask = nil
            dictationSendTask?.cancel()
            dictationSendTask = nil
            dictationCountdown = nil
            speechPlayer?.pause()
            speechPlayer = nil
            openingTask?.cancel()
            openingTask = nil
            voice.close()
            voice.onTranscript = nil
            voice.onTranscriptError = nil
            gate.stop()
            voice.endListening()
            // 마이크를 켠 채 나가면 다음 통화가 그 상태로 시작한다. 나가는
            // 길이라 받아쓸 이유도 없으므로 구간을 닫는다.
            if isDictating { voice.setDictating(false) }
            dictated = ""
            // 통화 화면을 떠나면 카메라도 끈다.
            camera.stop()
        }
        .task {
            // 포스터(이 단계 사진)와 클립 세트를 **동시에** 받는다. 예전에는 포스터를
            // 다 받은 뒤에야 클립을 물어서, 그만큼 이 단계 대기 영상이 늦게 떴다.
            async let poster: Void = loadPoster()
            await loadCallClips()
            await poster
        }
        .task {
            // 첫 마디는 클립 준비를 기다리지 않는다. 같은 `task` 에 두면 클립을 다 받은
            // 뒤에야 말이 시작돼 통화 앞머리가 그만큼 조용하다.
            guard !isConfessionSuccessDemo else { return }
            let generation = openingGeneration.token
            let task = Task { @MainActor in
                await loadGreetingIfNeeded(generation: generation)
            }
            openingTask = task
            await task.value
            if openingGeneration.accepts(generation) {
                openingTask = nil
            }
        }
        .task {
            await loadActions()
        }
        .task(id: callID) {
            // 사용자 행동을 보고 캐릭터가 먼저 한마디(서버 `call.reaction.*`). 판이 열린 뒤에만 돈다.
            await runReactionLoop()
        }
        .task {
            guard RelationshipStage.isGirlfriend(character.id) else { return }
            await loadWardrobe()
        }
        .task {
            // 회선을 미리 열어 둔다. 첫 답변이 올 때 열기 시작하면 그만큼 늦다.
            guard !isConfessionSuccessDemo else { return }
            await voice.connect()
        }
        .onDisappear {
            lipTicker?.cancel()
            releaseOverlayBandwidth()
            playingFollowup = nil
            followupURL = nil
            // 통화를 나갔는데 계속 받고 있으면 수백 MB 를 그냥 흘린다.
            CallMediaCache.shared.stopDraining()
        }
        .task {
            // 통화가 곧 미션이다. 시작을 서버에 남겨야 이번 판이 몇 단계에 도전하는지가
            // 정해지고, 끝날 때 그 단계까지 올릴 수 있다.
            #if DEBUG
            if isConfessionSuccessDemo {
                await prepareConfessionSuccessDemo()
                return
            }
            #endif
            await startCallSession()
        }
        .sheet(isPresented: $showWardrobe) {
            WardrobeSheet(
                character: character,
                stages: wardrobe,
                current: activeStage?.index,
                onPick: { index in
                    showWardrobe = false
                    changeStage(to: index)
                }
            )
            .presentationDetents([.height(360)])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showActions) {
            actionSheet
                .presentationDetents([.large])
                .presentationContentInteraction(.scrolls)
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
                // 통화 UI는 다크 테마(흰 글씨) — 라이트 모드에서도 시트를 어둡게 고정해 가독성 확보
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showTranscript) {
            transcriptSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
                .preferredColorScheme(.dark)
        }
        .onChange(of: result) { _, latest in
            // 결과가 준비되면 안내 층을 걷는다.
            if latest != nil {
                withAnimation(.easeOut(duration: 0.2)) { wrappingUp = false }
                // 통화는 여기서 끝이다. 결말 영상이 도는 위로 캐릭터 목소리가
                // 계속 흘러나오면 두 장면이 겹쳐 들린다.
                stopSpeech()
                voice.close()
            }
        }
        .animation(.easeIn(duration: 0.25), value: wrappingUp)
        .fullScreenCover(item: $result) { outcome in
            CallResultView(
                outcome: outcome,
                videoURL: resultVideoURL,
                characterID: character.id,
                characterName: character.name,
                // 관계 캐시는 정산 직후 이미 다음 값일 수 있다. 결과 문구와 CLEAR는
                // 이번에 실제로 통과한 통화 단계를 기준으로 해야 한다.
                stage: resultStage,
                hasNextStage: resultStage < 3,
                onRetry: {
                    result = nil
                    restartConversation()
                },
                onNextStage: {
                    let completed = activeStage?.index
                        ?? RelationshipStage.index(for: character.id)
                        ?? 1
                    // 결과 화면은 카탈로그 재조회가 늦어져도 멈추지 않는다. 실제 카드
                    // 정보는 곧 열릴 선택 화면이 다시 받으며, 여기서는 이동에 필요한
                    // 다음 번호만 보존한다.
                    let next = nextStageAfterSuccess ?? CallStage(
                        index: completed + 1,
                        name: RelationshipStage.name(forStage: completed + 1, characterID: character.id),
                        isUnlocked: true,
                        isCleared: false,
                        previousName: activeStage?.name
                    )
                    result = nil
                    onNextStage(next)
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
        // alert 로 띄운다. confirmationDialog 는 iOS 26 에서 누른 자리에 붙는
        // 팝오버로 그려져 말꼬리가 엉뚱한 곳에 생기고 화면을 덮는다.
        .alert(LocaleStore.text("{name}에게 고백할까요?").replacingOccurrences(of: "{name}", with: "\(character.name)"), isPresented: $showConfessConfirm) {
            if !turnsExhausted {
                Button("아직이요", role: .cancel) {}
            }
            Button("고백하기") { confess() }
        } message: {
            Text("이번 통화에서 한 번만 시도할 수 있어요.")
        }
        .alert(LocaleStore.text("로그인하고 고백할까요?"), isPresented: $showGuestConfessPrompt) {
            Button("나중에", role: .cancel) {}
            // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다.
            Button("로그인하러 가기") { authManager.signOut() }
        } message: {
            Text("고백은 결과가 남는 일이라 계정이 필요해요.\n로그인하면 지금 이 자리에서 이어서 할 수 있어요.")
        }
        .alert(LocaleStore.text("특별행동 영구 해금"), isPresented: Binding(
            get: { pendingActionPurchase != nil },
            set: { if !$0 { pendingActionPurchase = nil } }
        )) {
            Button("취소", role: .cancel) { pendingActionPurchase = nil }
            Button(purchasingAction ? "처리 중…" : LocaleStore.text("해금하기")) {
                purchasePendingAction()
            }
        } message: {
            Text(LocaleStore.text("{n} 크레딧을 사용해요. 한 번 해금하면 다시 차감되지 않아요.").replacingOccurrences(of: "{n}", with: "\(pendingActionPurchase?.creditPrice ?? 0)"))
        }
        .alert(LocaleStore.text("특별행동 안내"), isPresented: Binding(
            get: { actionAccessMessage != nil },
            set: { if !$0 { actionAccessMessage = nil } }
        )) {
            Button("확인", role: .cancel) { actionAccessMessage = nil }
        } message: {
            Text(actionAccessMessage ?? "")
        }
        .alert(LocaleStore.text("크레딧이 부족해요"), isPresented: $actionCreditShort) {
            if AppConfig.creditPurchaseEnabled {
                Button("나중에", role: .cancel) {}
                Button(LocaleStore.text("크레딧 충전하기")) { showActionRecharge = true }
            } else {
                Button("확인", role: .cancel) {}
            }
        } message: {
            if AppConfig.creditPurchaseEnabled {
                Text("충전한 뒤 다시 해금해 주세요.")
            }
        }
        .sheet(isPresented: $showActionRecharge) {
            CreditRechargeSheet(onClose: { showActionRecharge = false })
        }
        .alert("마이크 접근이 꺼져 있어요", isPresented: $showMicrophoneSettings) {
            Button("설정으로 이동") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("설정에서 마이크 접근을 허용하면 음성으로 대화할 수 있어요.")
        }
        .alert(LocaleStore.text("오류"), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            if callRecovery == .start {
                Button("나가기", role: .cancel) {
                    callRecovery = nil
                    onBack()
                }
            } else if callRecovery == nil {
                Button("확인", role: .cancel) {}
            }
            if callRecovery != nil {
                Button("다시 시도") { retryFailedCallOperation() }
            }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// 결과 화면이 기준으로 삼는 단계 — 이번에 실제로 도전한 통화 단계. 3(여자친구)을 깨면 다음 단계가 없다.
    private var resultStage: Int {
        activeStage?.index ?? RelationshipStage.index(for: character.id) ?? 0
    }

    /// 받아 둔 파일이 있으면 로컬 경로로 재생한다(네트워크 대기로 인한 검은 화면 방지).
    private var idlePlaybackURLs: [URL] {
        _ = cacheGeneration
        let remote = callClips?.idleURLs(mood: mood) ?? []
        return remote.map { CallMediaCache.shared.playbackURL(for: $0) }
    }

    @ViewBuilder
    private var videoBackground: some View {
        // 바탕(링 또는 통짜 idle)과 감정/행동 클립을 **겹쳐 둔다.**
        //
        // 바꿀 때 뷰를 새로 만들면 그때부터 8MB 를 열어서 첫 프레임까지 검은
        // 화면이 남는다. 답변이 오는 즉시 클립을 물려 첫 프레임까지 준비시켜
        // 두고, 교체 순간에는 보이기와 재생만 바꾼다. 립싱크가 없는 캐릭터도
        // 같은 오버레이를 쓴다 — 바탕만 다르다.
        ZStack {
            legacyVideoBackground
            if let armed = followupURL ?? playingFollowup {
                    ActionClipPlayerView(
                        videoURL: armed,
                        isPlaying: playingFollowup != nil,
                        playRange: followupRange,
                        rate: followupRate,
                        onFirstFrame: {
                            // 첫 프레임이 준비됐다 = 지금 틀면 검은 화면이 없다.
                            //
                            // 예전에는 여기서 말이 끝나기를 기다렸다. 감정 표현은 말을
                            // 마치고 짓는 표정이라는 전제였는데, 실제로는 자막이 뜨고도
                            // 몇 초 동안 화면이 그대로라 굳은 것처럼 보였다.
                            // 고른 즉시 트는 게 낫다 — 말과 겹쳐도 화면은 살아 있다.
                            if let armed = followupURL, playingFollowup == nil {
                                if let readyAt = clipReadyAt {
                                    AppTrace.send(String(
                                        format: "⏱ 클립 재생 시작 %.2f초 (준비 완료 → 화면)",
                                        Date().timeIntervalSince(readyAt)
                                    ))
                                }
                                startFollowup(armed)
                            }
                        }
                    ) {
                        // 클립이 끝났다. 세워 뒀던 링을 같은 프레임에서 다시 돌린다.
                        releaseOverlayBandwidth()
                        followupStartedAt = nil
                        playingFollowup = nil
                        followupRange = nil
                        // 좋은 클립 뒤엔 좋은 idle, 나쁜 클립 뒤엔 나쁜 idle 로 잇는다.
                        if let m = followupMood, m != mood {
                            mood = m
                            prefetch(callClips?.idleURLs(mood: m) ?? [])
                        }
                        followupMood = nil
                    }
                    .opacity(playingFollowup != nil ? 1 : 0)
                    .allowsHitTesting(false)
                    // 주소가 바뀌면 플레이어를 새로 세운다 — 재사용하면 옛 영상이 나온다.
                    .id(armed)
            }
        }
    }


    private var legacyVideoBackground: some View {
        CallSessionVideoPlayerView(
            // 번들에 넣어 둔 폴백 영상은 쓰지 않는다. 그건 특정 캐릭터(김민지)의 영상이라
            // 서버 클립이 늦으면 통화 상대가 아닌 사람이 화면에 떴다. 없으면 검은 화면이 낫다.
            placeholderResourceName: nil,
            idleURLs: idlePlaybackURLs,
            stage: activeStage?.index,
            queuedResponses: $queuedResponses,
            isMuted: muted,
            posterURL: posterURL,
            onResponsePlaybackStarted: handleResponsePlaybackStarted,
            onResponsePlayingChanged: { isResponsePlaying = $0 },
            rateOverride: configuredVideoRate
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 한 줄로 끝낸다. 이름은 영상만 봐도 누군지 알 수 있어 뺐고,
    /// 미션·진행은 버튼 사이 남는 폭에 넣어 화면을 더 가리지 않게 했다.
    private var headerBar: some View {
        HStack(spacing: 8) {
            Button {
                if result == nil {
                    // 미션 통화는 나가도 판이 남는다 — 다시 들어오면 남은 턴과 호감도를 잇고,
                    // 새로 하고 싶으면 스테이지 화면의 "처음부터 다시"를 고른다. 잃는 게 없어 묻지 않는다.
                    // 여자친구 자유 통화는 이어 할 판이 아니라 그냥 전화라서 끊는다.
                    if RelationshipStage.isGirlfriend(character.id) {
                        leaveWithoutSettling()
                    } else {
                        leaveKeepingRun()
                    }
                } else {
                    onBack()
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .buttonStyle(SpringPressButtonStyle(pressedScale: 0.94))

            Spacer(minLength: 4)

            // 여자친구가 되면 고백할 일이 없다. 비활성으로 남겨 두면
            // '눌러야 하는데 안 눌리는 것'으로 읽히므로 아예 지운다.
            if !RelationshipStage.isGirlfriend(character.id) {
                // 고백이 곧 이 통화의 미션이자 끝이다. 예고 문구와 별도 버튼을 두는 대신
                // 여기 하나로 합쳤다 — 누르면 고백하고, 그 결과가 곧 통화 결과가 된다.
                //
                // 10턴째에 자동으로 넘어가던 것도 없앴다. 마지막 대사를 읽기도 전에 화면이
                // 바뀌어서 무엇 때문에 그 결과가 나왔는지 볼 틈이 없었다.
                // 게스트에게 고백은 결과 판정까지 가는 길이라 열어 줄 수 없다. 대신
                // 잠그지 않는다 — 눌러 봐야 무엇이 가입 너머에 있는지 알게 된다.
                Button {
                    if authManager.isGuest {
                        showGuestConfessPrompt = true
                    } else if turnsExhausted {
                        showWrapUpConfirm = true
                    } else {
                        showConfessConfirm = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("고백하기")
                            .font(.app(12, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, canConfess ? 14 : 11)
                    .frame(height: 34)
                    .background(
                        LinearGradient(
                            colors: canConfess
                                ? [Self.romancePink, Color(red: 1, green: 0.45, blue: 0.42)]
                                : [.white.opacity(0.22), .white.opacity(0.22)],
                            startPoint: .leading, endPoint: .trailing
                        ),
                        in: Capsule()
                    )
                    .shadow(
                        color: canConfess ? Self.romancePink.opacity(0.45) : .black.opacity(0.25),
                        radius: canConfess ? 12 : 8, y: 3
                    )
                    .scaleEffect(canConfess && turnsExhausted ? 1.06 : 1)
                }
                .buttonStyle(SpringPressButtonStyle())
                // 몇 마디는 나눠 봐야 고백이 성립한다. 눌러도 아무 일이 없으면 고장으로
                // 읽히므로, 그 전에는 눌리지 않는다는 걸 흐린 색으로 보여 준다.
                .disabled(!canConfess)
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: canConfess)
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: turnsExhausted)
            }
        }
        // 단계 표기는 **화면 한가운데**에 고정한다.
        //
        // 예전에는 좌우 버튼 사이에 Spacer 로 끼워 넣었는데, 뒤로가기(34pt)와
        // 고백 버튼의 폭이 달라 그 가운데가 화면 가운데가 아니었다 — 늘 왼쪽으로
        // 치우쳐 보였다. 오버레이로 얹으면 양옆 폭과 무관하게 정확히 중앙에 선다.
        .frame(minHeight: RelationshipStage.isGirlfriend(character.id) ? 44 : 56)
        .overlay { stageIndicator }
    }

    /// 헤더 한가운데에 서는 단계 표기.
    @ViewBuilder
    private var stageIndicator: some View {
        // 여자친구는 오를 단계가 없어 미션이 의미 없다.
        // 대신 이름과, 지금 어느 단계에서 만나고 있는지를 보여준다.
        if RelationshipStage.isGirlfriend(character.id) {
            // 이미 여자친구다. 단계도 미션도 끝난 얘기라 이름만 남긴다.
            Text(character.name)
                .font(.app(17, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .allowsHitTesting(false)
        } else {
            // 통화 중에는 단계 번호와 턴 수만 남긴다. 관계 단계 문구는 진입 전 화면에서
            // 이미 보여 주므로 여기까지 반복하면 영상 위 헤더만 불필요하게 커진다.
            // 호감도 게이지는 여기서 뺐다 — 얼굴을 가릴 때가 있어 따로 끌어 옮기는 층(affinityMeterLayer)에 둔다.
            VStack(spacing: 2) {
                missionBar
                turnText
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            // 좌우 버튼과 겹치지 않게 폭을 가둔다.
            .frame(maxWidth: 190)
            // 표기는 읽는 것이지 누르는 것이 아니다 — 뒤 버튼의 탭을 막지 않는다.
            .allowsHitTesting(false)
        }
    }

    /// 위: 몇 번째 단계인지.
    ///
    /// 미션 문구를 같이 달고 있었는데 뺐다. 들어가기 전 소개에서 이미 읽은 말이고,
    /// 통화 중에 눈이 가야 하는 건 얼굴이지 머리말이 아니다. 대신 남은 둘을 키웠다 —
    /// 작게 여러 개보다 크게 두 개가 읽힌다.
    private var missionBar: some View {
        Text(CallMission.stageBadgeText(
            activeStage: activeStage,
            completedRelationshipStage: RelationshipStage.index(for: character.id)
        ))
            .font(.app(13, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(.black.opacity(0.4), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
    }

    /// 아래: 몇 턴을 썼는지.
    private var turnText: some View {
        let warning = remainingTurns <= 3
        let used = min(usedTurns, Self.maxTurns)
        return Text("\(used)/\(Self.maxTurns)")
            .font(.app(13, weight: .black))
            .foregroundStyle(warning ? Self.warmOrange : .white)
            .animation(.easeOut(duration: 0.25), value: remainingTurns)
    }

    private static let warmOrange = Color(red: 1, green: 0.55, blue: 0.32)

    private func affinityMeter(_ affinity: ConversationStreamEvent.AssessmentReady.Affinity?) -> some View {
        let hidden = AffinityLabels.isHidden(usedTurns: usedTurns, assessedTurn: affinity?.lastTurn?.turnNo ?? 0)
        let progress = affinity.map { min(max(Double($0.score) / Double(max($0.target, 1)), 0), 1) } ?? 0
        return VStack(spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Self.romancePink)
                Text("호감도")
                    .font(.app(9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                Spacer(minLength: 3)
                if hidden {
                    Text("아직 비밀")
                        .font(.app(9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                } else if let affinity {
                    Text("\(affinity.score)")
                        .font(.app(11, weight: .black))
                        .foregroundStyle(.white)
                    Text(LocaleStore.text("/ {n}점").replacingOccurrences(of: "{n}", with: "\(affinity.target)"))
                        .font(.app(9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                } else {
                    Text("대화 후 반영")
                        .font(.app(9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                }
            }
            if !hidden {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.white.opacity(0.25))
                            .frame(height: 2)
                        Capsule()
                            .fill(LinearGradient(
                                colors: [Self.romancePink.opacity(0.38), Self.romancePink],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            .frame(width: geometry.size.width * progress)
                            .frame(height: 2)
                        Image(systemName: "heart.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .offset(x: 4)
                        ZStack {
                            Circle()
                                .fill(.black.opacity(0.9))
                                .overlay { Circle().stroke(.white.opacity(0.3), lineWidth: 1) }
                            Image(systemName: "heart.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Self.romancePink)
                        }
                        .frame(width: 18, height: 18)
                        .offset(x: max(0, (geometry.size.width - 18) * progress))
                        .shadow(color: Self.romancePink.opacity(0.35), radius: 5)
                        .animation(.easeOut(duration: 0.65), value: affinity?.score ?? 0)
                    }
                }
                .frame(height: 18)
            }
            if !hidden, let affinityDelta {
                Text(affinityDeltaLabel(affinityDelta, category: affinity?.lastTurn?.topCategory))
                    .font(.app(9, weight: .bold))
                    .foregroundStyle(affinityDelta < 0 ? .white.opacity(0.72) : Self.romancePink)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hidden ? LocaleStore.text("호감도, 아직 비밀") : affinity.map {
            String(format: LocaleStore.text("호감도 %d, 목표 %d"), $0.score, $0.target)
        } ?? LocaleStore.text("호감도, 대화 후 반영"))
    }

    private func affinityDeltaLabel(_ delta: Int, category: String?) -> String {
        AffinityLabels.delta(delta, category: category)
    }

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
                    .font(.app(12, weight: .semibold))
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
        return nil
    }

    /// 마이크 버튼의 색만으로는 음소거인지, 자동 감지가 켜져 있는지 알기 어렵다.
    /// 통화 회선이 선 뒤에는 현재 상태를 한 줄로 함께 보여 준다.
    @ViewBuilder
    private var microphoneStatus: some View {
        if callID != nil {
            HStack(spacing: 6) {
                Image(systemName: gate.muted
                      ? "mic.slash.fill"
                      : (isDictating ? "waveform" : "mic.fill"))
                    .font(.system(size: 11, weight: .bold))

                Text(gate.muted
                     ? LocaleStore.text("마이크 꺼짐")
                     : (isDictating ? "음성 인식 중" : LocaleStore.text("마이크 켜짐 · 자동 감지")))
                    .font(.app(12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(
                gate.muted ? Color.white.opacity(0.62) : AppTheme.romancePink
            )
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(.black.opacity(0.5), in: Capsule())
            .overlay {
                Capsule().stroke(
                    gate.muted ? .white.opacity(0.14) : AppTheme.romancePink.opacity(0.45),
                    lineWidth: 1
                )
            }
            .animation(.easeOut(duration: 0.16), value: gate.muted)
            .animation(.easeOut(duration: 0.16), value: isDictating)
        }
    }

    private static let romancePink = AppTheme.romancePink

    // MARK: - 카메라 관찰

    /// 카메라 관찰의 수명·안내·권한. `body` 의 수식어 사슬이 길어 타입 검사가 끝나지 않아서 따로 둔다.
    private func withCameraLifecycle<Content: View>(_ content: Content) -> some View {
        content
        // 통화가 끝나 결과·마무리·게스트 벽이 뜨면 카메라를 끈다.
        .onChange(of: result) { _, latest in
            if latest != nil { camera.stop() }
        }
        .onChange(of: wrappingUp) { _, active in
            if active { camera.stop() }
        }
        .onChange(of: guestBlock?.id) { _, block in
            if block != nil { camera.stop() }
        }
        // 말하는 동안에는 입이 계속 움직인다. 엔진이 입 모양을 사실로 내지 않게 알린다.
        .onChange(of: gate.open) { _, open in
            camera.setUserSpeaking(open)
        }
        .onChange(of: camera.state) { _, state in
            switch state {
            case .denied: showCameraDenied = true
            case .unavailable: showCameraUnavailable = true
            default: break
            }
        }
        .sheet(isPresented: $showCameraNotice) {
            cameraNoticeSheet
                .presentationDetents([.height(300)])
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
                .preferredColorScheme(.dark)
        }
        .alert("카메라 접근이 꺼져 있어요", isPresented: $showCameraDenied) {
            Button("설정으로 이동") {
                camera.acknowledgeDenied()
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("취소", role: .cancel) { camera.acknowledgeDenied() }
        } message: {
            Text("설정에서 카메라 접근을 허용하면 표정과 손짓을 폰 안에서 읽을 수 있어요.")
        }
        .alert("카메라를 열 수 없어요", isPresented: $showCameraUnavailable) {
            Button("확인", role: .cancel) {}
        }
    }

    /// 마이크 상태 옆의 카메라 켜기/끄기. 통화 회선이 선 뒤에만 보인다.
    @ViewBuilder
    private var cameraToggle: some View {
        if callID != nil, result == nil, !wrappingUp, guestBlock == nil {
            Button(action: toggleCamera) {
                HStack(spacing: 6) {
                    Image(systemName: camera.isOn ? "camera.fill" : "camera")
                        .font(.system(size: 11, weight: .bold))
                    Text(camera.isOn ? "카메라 끄기" : "카메라 켜기")
                        .font(.app(12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(camera.isOn ? AppTheme.romancePink : Color.white.opacity(0.85))
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(.black.opacity(0.5), in: Capsule())
                .overlay {
                    Capsule().stroke(
                        camera.isOn ? AppTheme.romancePink.opacity(0.45) : .white.opacity(0.14),
                        lineWidth: 1
                    )
                }
            }
            .buttonStyle(SpringPressButtonStyle(pressedScale: 0.96))
            .animation(.easeOut(duration: 0.16), value: camera.isOn)
        }
    }

    private func toggleCamera() {
        if camera.isOn {
            camera.stop()
            return
        }
        // 처음 한 번은 무엇을 하는지 먼저 알린다. 켜기를 누른 뒤에 권한을 묻는다.
        guard cameraNoticeAccepted else {
            showCameraNotice = true
            return
        }
        startCamera()
    }

    private func startCamera() {
        camera.setUserSpeaking(gate.open)
        Task { await camera.start() }
    }

    /// 처음 켤 때 한 번만 보이는 안내.
    private var cameraNoticeSheet: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(AppTheme.romancePink)
                .frame(width: 52, height: 52)
                .background(.white.opacity(0.1), in: Circle())
            Text("표정과 손짓을 폰 안에서만 읽어요. 화면은 저장하거나 어디에도 보내지 않아요.")
                .font(.app(15, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    showCameraNotice = false
                } label: {
                    Text("취소")
                        .font(.app(15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }
                Button {
                    cameraNoticeAccepted = true
                    showCameraNotice = false
                    startCamera()
                } label: {
                    Text("켜기")
                        .font(.app(15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(AppTheme.romancePink, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 16)
    }

    private var showsSelfView: Bool {
        camera.isOn && result == nil && !wrappingUp && guestBlock == nil
    }

    private var selfViewSize: CGSize {
        let width: CGFloat = selfViewLarge ? 160 : 96
        return CGSize(width: width, height: width * 4 / 3)
    }

    /// 내 카메라 화면(셀프 뷰). 거울처럼 뒤집어 보여 준다.
    /// 누르면 크게/작게, 길게 누르면 카메라 끄기, 끌면 가까운 모서리에 붙는다.
    private var selfViewLayer: some View {
        GeometryReader { geometry in
            let size = selfViewSize
            let anchor = selfViewCenter(corner: selfViewCorner, in: geometry.size, size: size)
            selfView(size: size)
                .position(x: anchor.x + selfViewDrag.width, y: anchor.y + selfViewDrag.height)
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { selfViewDrag = $0.translation }
                        .onEnded { value in
                            let end = CGPoint(
                                x: anchor.x + value.predictedEndTranslation.width,
                                y: anchor.y + value.predictedEndTranslation.height
                            )
                            let corner = nearestSelfViewCorner(to: end, in: geometry.size, size: size)
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                selfViewCorner = corner
                                selfViewDrag = .zero
                            }
                        }
                )
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selfViewLarge)
    }

    private func selfView(size: CGSize) -> some View {
        ZStack {
            Color.black
            CallCameraPreview(session: camera.captureSession)
            if camera.multiplePeople {
                Color.black.opacity(0.45)
                Text("여러 명이 보여요")
                    .font(.app(11, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.35), lineWidth: 1)
        }
        // 폰 안에서만 쓴다는 표시.
        // 길게 누르면 진단 표시(시험 빌드에서만). 셀프 뷰의 '길게 눌러 끄기'보다 먼저 받는다.
        .overlay(alignment: .bottomLeading) {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(observationDebugVisible ? Color.green.opacity(0.8) : Color.black.opacity(0.55), in: Circle())
                .padding(5)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.6) { toggleObservationDebug() }
        }
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { selfViewLarge.toggle() }
        .onLongPressGesture(minimumDuration: 0.6) { camera.stop() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("내 카메라 화면, 폰 안에서만 읽어요"))
        .accessibilityHint(Text("누르면 크기가 바뀌고, 길게 누르면 카메라가 꺼져요"))
        .accessibilityAddTraits(.isButton)
    }

    private func toggleObservationDebug() {
        if observationDebugVisible {
            observationDebugVisible = false
            camera.debugEnabled = false
            return
        }
        Task {
            guard await CallCameraObserver.debugAllowed() else { return }
            camera.debugEnabled = true
            observationDebugVisible = true
        }
    }

    /// 관찰 진단 표시: 지금 프레임에서 본 것, 다음 턴에 실릴 것, 마지막으로 보낸 것.
    /// 손을 막지 않도록 터치는 통과시킨다. 끄려면 자물쇠를 다시 길게 누른다.
    private var observationDebugPanel: some View {
        let frame = camera.debugFrame
        var lines: [String] = []
        if let frame {
            lines.append(String(format: "%.0fms · 얼굴 %d · %@", frame.ms, frame.faceCount, frame.speaking ? "말하는 중" : "조용"))
            lines.append("표정: " + (frame.faceWords.isEmpty ? "-" : frame.faceWords.joined(separator: ", ")))
            lines.append("확률: " + frame.topProbs.joined(separator: " · "))
            lines.append("손: " + (frame.hands.isEmpty ? "-" : frame.hands.joined(separator: " / ")))
            lines.append("안정 모양: " + (frame.stableShapes.isEmpty ? "-" : frame.stableShapes.joined(separator: ", ")))
            lines.append("── 지금 켜진 것")
            lines.append(contentsOf: frame.live.isEmpty ? ["-"] : frame.live)
        } else {
            lines.append("분석 대기 중…")
        }
        lines.append("── 다음 턴에 실릴 것")
        lines.append(camera.debugPendingJSON())
        if let sent = camera.debugLastSent {
            lines.append("── 마지막으로 보낸 것 (\(Int(Date().timeIntervalSince(sent.at)))초 전)")
            lines.append(sent.json)
        }
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(line.hasPrefix("──") ? Color.yellow : Color.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8)
        .frame(maxWidth: 300, alignment: .leading)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.top, 110)
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private static let affinityMeterWidth: CGFloat = 170

    /// 마이크 진단 한 줄(DOKILABS_MIC_DIAGNOSTICS=1 일 때만). body 타입 검사를 줄이려고 따로 뺐다.
    private var micDiagnosticsLine: some View {
        let state: String = gate.open ? "OPEN" : "CLOSED"
        let color: Color = gate.inputFrames == 0 ? .red : .yellow
        return Text("MIC tap \(gate.inputFrames) · peak \(Int(gate.inputPeak)) · \(state)")
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(color)
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
    }

    /// 영상 위에 뜨는 층들. 호감도 게이지는 도전 통화에만 — 얼굴을 가릴 수 있어 끌어 옮긴다.
    /// 내 카메라 화면은 헤더와 아래 묶음(자막·입력창) 사이에서만 움직인다.
    private var floatingLayers: some View {
        ZStack {
            if !RelationshipStage.isGirlfriend(character.id) {
                affinityMeterLayer
            }
            if showsSelfView {
                selfViewLayer
                    .transition(.opacity)
            }
            if showsSelfView && observationDebugVisible {
                observationDebugPanel
            }
        }
    }

    /// 끌어 옮기는 호감도 게이지. 2026-10-21
    ///
    /// 헤더 가운데 붙어 있던 게이지가 캐릭터 얼굴을 가릴 때가 있었다. 조금(8pt) 넘게 끌어야 움직이고,
    /// 헤더 아래·아래 묶음 위·화면 좌우 안쪽으로 가둔다. 놓으면 그 자리를 비율로 남긴다.
    private var affinityMeterLayer: some View {
        GeometryReader { geometry in
            let bounds = affinityMeterBounds(in: geometry.size)
            let anchor = CGPoint(
                x: bounds.minX + bounds.width * affinityMeterX,
                y: bounds.minY + bounds.height * affinityMeterY
            )
            let current = clamped(
                CGPoint(x: anchor.x + affinityMeterDrag.width, y: anchor.y + affinityMeterDrag.height),
                to: bounds
            )
            affinityMeter(affinity)
                .frame(width: Self.affinityMeterWidth)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { affinityMeterSize = $0 }
                .contentShape(RoundedRectangle(cornerRadius: 9))
                .position(current)
                .gesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { affinityMeterDrag = $0.translation }
                        .onEnded { value in
                            let end = clamped(
                                CGPoint(x: anchor.x + value.translation.width, y: anchor.y + value.translation.height),
                                to: bounds
                            )
                            affinityMeterX = bounds.width > 0 ? Double((end.x - bounds.minX) / bounds.width) : 0.5
                            affinityMeterY = bounds.height > 0 ? Double((end.y - bounds.minY) / bounds.height) : 0
                            affinityMeterDrag = .zero
                        }
                )
        }
    }

    /// 게이지 가운데가 설 수 있는 영역. 위는 헤더 아래, 아래는 자막·입력창 묶음 위, 좌우는 화면 안쪽.
    private func affinityMeterBounds(in container: CGSize) -> CGRect {
        let margin: CGFloat = 8
        let half = CGSize(width: affinityMeterSize.width / 2, height: affinityMeterSize.height / 2)
        let minX = margin + half.width
        let maxX = max(minX, container.width - margin - half.width)
        let minY = headerChromeHeight + margin + half.height
        let maxY = max(minY, container.height - bottomChromeHeight - margin - half.height)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func clamped(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, rect.minX), rect.maxX), y: min(max(point.y, rect.minY), rect.maxY))
    }

    /// 모서리별 셀프 뷰 가운데. 위는 헤더 아래, 아래는 자막·입력창 묶음 위.
    private func selfViewCenter(corner: SelfViewCorner, in container: CGSize, size: CGSize) -> CGPoint {
        let margin: CGFloat = 12
        let top = headerChromeHeight + margin + size.height / 2
        // 아래 묶음 위에 자리가 없으면 위 모서리에 붙인다.
        let bottom = max(top, container.height - bottomChromeHeight - margin - size.height / 2)
        let leading = margin + size.width / 2
        let trailing = container.width - margin - size.width / 2
        switch corner {
        case .topLeading: return CGPoint(x: leading, y: top)
        case .topTrailing: return CGPoint(x: trailing, y: top)
        case .bottomLeading: return CGPoint(x: leading, y: bottom)
        case .bottomTrailing: return CGPoint(x: trailing, y: bottom)
        }
    }

    private func nearestSelfViewCorner(to point: CGPoint, in container: CGSize, size: CGSize) -> SelfViewCorner {
        let corners: [SelfViewCorner] = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]
        return corners.min { a, b in
            let pa = selfViewCenter(corner: a, in: container, size: size)
            let pb = selfViewCenter(corner: b, in: container, size: size)
            return hypot(pa.x - point.x, pa.y - point.y) < hypot(pb.x - point.x, pb.y - point.y)
        } ?? .topTrailing
    }

    /// 현재 대화 턴의 사용자 발화와 이어지는 캐릭터 문장들. 지난 턴은 넣지 않는다.
    private var currentTurnSubtitleMessages: [ChatMessage] {
        var current = replyHistory.messageIDs.compactMap { id in
            messages.first { $0.id == id }
        }.filter { !$0.fromMe }
        if let provisionalSubtitle, !provisionalSubtitle.isEmpty {
            current.append(
                ChatMessage(id: -2, fromMe: false, text: provisionalSubtitle, kind: .call)
            )
        }
        return current
    }

    /// 펼쳤을 때 보여 줄 것 — 이번 통화의 말. 여자친구 자유 통화는 지난 이력을 앞에 붙인다.
    ///
    /// 이번 턴만 보여 주면 펼쳐도 두세 줄뿐이라 위로 끌어올릴 것이 없다. 놓친 말을
    /// 다시 보려고 펴는 자리이므로 통화 처음까지 거슬러 갈 수 있어야 한다.
    private var currentCallHistoryMessages: [ChatMessage] {
        var all = messages.filter { $0.kind == .call }
        if let provisionalSubtitle, !provisionalSubtitle.isEmpty {
            all.append(
                ChatMessage(id: -2, fromMe: false, text: provisionalSubtitle, kind: .call)
            )
        }
        return all
    }

    /// 펼친 자막에는 이번 통화에서 주고받은 말만 표시한다.
    private var expandedSubtitleMessages: [ChatMessage] { currentCallHistoryMessages }

    /// 통화 자막 — 평소에는 캐릭터가 방금 말한 한 문장만 보여 준다.
    ///
    /// 통화는 얼굴을 보는 화면이라 대화 로그가 쌓이면 영상을 가린다. 실제 통화에서도
    /// 지난 말을 다시 읽지 않으니, 자막처럼 마지막 발화만 남기고 지나간 것은 흘려보낸다.
    /// 다만 현재 응답 턴에 문장이 여러 개면 위의 작은 표시로 그 턴만 펼쳐 볼 수 있다.
    private var subtitleMessage: ChatMessage? {
        currentTurnSubtitleMessages.last
    }

    /// 지난 이력이 있거나, 이번 통화에서 두 마디 이상 오갔을 때만 펼칠 것이 있다.
    private var canExpandTurnHistory: Bool {
        currentCallHistoryMessages.count > 1
    }

    @ViewBuilder
    private var chatLogSection: some View {
        if subtitleMessage != nil {
            VStack(spacing: 2) {
                if canExpandTurnHistory {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            isTurnHistoryExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: isTurnHistoryExpanded ? "chevron.down" : "chevron.up")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 26, height: 16)
                            .background(.black.opacity(0.48), in: Capsule())
                            .frame(width: 44, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isTurnHistoryExpanded ? "이번 턴 대화 접기" : LocaleStore.text("이번 턴 대화 펼치기"))
                    .accessibilityIdentifier("call-turn-history-toggle")
                }

                if isTurnHistoryExpanded && canExpandTurnHistory {
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(spacing: 7) {
                                ForEach(expandedSubtitleMessages) { message in
                                    subtitleBubble(message).id(message.id)
                                }
                            }
                        }
                        .defaultScrollAnchor(.bottom)
                        .frame(height: min(CGFloat(expandedSubtitleMessages.count) * 72, 232))
                        // 맨 아래에 붙어 있는지 지켜본다. 24pt 는 손가락이 살짝 떨려도
                        // 붙어 있는 것으로 봐 주는 여유다.
                        .onScrollGeometryChange(for: Bool.self) { geo in
                            geo.contentOffset.y + geo.containerSize.height
                                >= geo.contentSize.height - 24
                        } action: { _, atBottom in
                            subtitleAtBottom = atBottom
                        }
                        .onAppear {
                            subtitleAtBottom = true
                            guard let latestID = expandedSubtitleMessages.last?.id else { return }
                            DispatchQueue.main.async {
                                proxy.scrollTo(latestID, anchor: .bottom)
                            }
                        }
                        // 위로 올려 읽는 중이면 따라가지 않는다. 읽던 자리가 밀려
                        // 내려가면 다시 찾아 올라와야 한다.
                        .onChange(of: expandedSubtitleMessages.count) { _, _ in
                            guard subtitleAtBottom,
                                  let latestID = expandedSubtitleMessages.last?.id else { return }
                            proxy.scrollTo(latestID, anchor: .bottom)
                        }
                        .onChange(of: provisionalSubtitle) { _, value in
                            guard subtitleAtBottom, value != nil else { return }
                            proxy.scrollTo(-2, anchor: .bottom)
                        }
                        // 스트리밍 중에는 같은 임시 행의 글자만 바뀌므로 count가
                        // 변하지 않는다. 마지막 행의 텍스트도 감시해야 새로 생성되는
                        // 자막을 계속 따라간다.
                        .onChange(of: expandedSubtitleMessages.last?.text) { _, _ in
                            guard subtitleAtBottom,
                                  let latestID = expandedSubtitleMessages.last?.id else { return }
                            DispatchQueue.main.async {
                                proxy.scrollTo(latestID, anchor: .bottom)
                            }
                        }
                        // 따라가기를 멈춘 동안에는 돌아갈 길을 준다.
                        .overlay(alignment: .bottomTrailing) {
                            if !subtitleAtBottom {
                                Button {
                                    guard let latestID = expandedSubtitleMessages.last?.id
                                    else { return }
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        proxy.scrollTo(latestID, anchor: .bottom)
                                    }
                                } label: {
                                    Image(systemName: "arrow.down")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 30, height: 30)
                                        .background(.black.opacity(0.6), in: Circle())
                                        .overlay { Circle().stroke(.white.opacity(0.18), lineWidth: 1) }
                                }
                                .buttonStyle(.plain)
                                .padding(.trailing, 4)
                                .padding(.bottom, 4)
                                .transition(.opacity.combined(with: .scale))
                                .accessibilityLabel("맨 아래로")
                            }
                        }
                        .animation(.easeOut(duration: 0.18), value: subtitleAtBottom)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let latest = subtitleMessage {
                    subtitleBubble(latest)
                        // 말이 바뀔 때마다 갈아 끼운다. 밀려 올라가면 자막이 아니라 로그로 읽힌다.
                        .id(latest.id)
                        .transition(.opacity)
                        .animation(.easeOut(duration: 0.22), value: latest.id)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .animation(.easeInOut(duration: 0.22), value: isTurnHistoryExpanded)
        }
    }

    private func subtitleBubble(_ message: ChatMessage) -> some View {
        // 이름은 **위에** 둔다. 이름과 본문을 한 줄에 나란히 세우면 본문이 남는 폭
        // 안에서만 자라고, 폭을 넘으면 상자가 세로로 크는 대신 그냥 잘린다 —
        // 실제로 "좀 심심해진" 에서 문장이 끊겨 보였다.
        VStack(alignment: .leading, spacing: 3) {
            Text(message.fromMe ? "나" : character.name)
                .font(.app(12, weight: .bold))
                .foregroundStyle(message.fromMe ? AppTheme.romancePink : .white.opacity(0.75))
                .lineLimit(1)

            // 길어지면 자란다. 넉 줄이 한계이고, 그 뒤로는 넘치는 만큼 앞이 밀려
            // 나가 지금 하는 말이 늘 아래에 남는다. 높이를 고정하면 짧은 말에도 큰
            // 상자가 떠서 얼굴을 가린다 — 내용만큼만 쓰다가 한계에서 멈춰야 한다.
            Text(message.text)
                .font(.app(15, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(Self.subtitleMaxLines)
                .truncationMode(.head)
                // 길이에 맞춰 세로로 자란다. 이게 없으면 한 줄에 갇힌다.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12), lineWidth: 1)
        }
        // 자막을 눌러도 화살표와 같은 일을 한다 — 카드를 폈다 접는다.
        // 시트를 띄우던 예전 동작은 걷어냈다. 읽는 도중 손이 스치면 화면을 덮어,
        // 읽으려던 글이 가려졌다.
        .contentShape(Rectangle())
        .onTapGesture {
            guard canExpandTurnHistory else { return }
            withAnimation(.easeInOut(duration: 0.22)) { isTurnHistoryExpanded.toggle() }
        }
    }

    /// 통화 중 나눈 대화 전체. 자막을 누르면 열린다.
    private var transcriptSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Text("대화 내용")
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(LocaleStore.text("{n}/{n2}턴").replacingOccurrences(of: "{n}", with: "\(usedTurns)").replacingOccurrences(of: "{n2}", with: "\(Self.maxTurns)"))
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(messages) { message in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(message.fromMe ? "나" : character.name)
                                    .font(.app(12, weight: .bold))
                                    .foregroundStyle(
                                        message.fromMe
                                            ? AppTheme.romancePink : .white.opacity(0.7)
                                    )
                                Text(message.text)
                                    .font(.app(15))
                                    .foregroundStyle(.white)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(message.id)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .onAppear {
                    // 열면 마지막 말부터 보인다. 방금 놓친 걸 보려고 여는 자리다.
                    transcriptAtBottom = true
                    if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
                .onScrollGeometryChange(for: Bool.self) { geo in
                    geo.contentOffset.y + geo.containerSize.height
                        >= geo.contentSize.height - 24
                } action: { _, atBottom in
                    transcriptAtBottom = atBottom
                }
                .onChange(of: messages.last?.text) { _, _ in
                    guard transcriptAtBottom, let last = messages.last else { return }
                    DispatchQueue.main.async {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    /// 게스트가 체험 분량을 다 썼을 때 덮는 화면.
    ///
    /// 재시도 버튼을 주지 않는다. 눌러도 같은 벽이라 "고장났다"로 읽힌다 — 무엇을 하면
    /// 이어서 할 수 있는지만 말한다.
    private func guestWall(_ block: GuestBlock) -> some View {
        let title: String
        let body: String
        switch block {
        case .calls(let n):
            title = LocaleStore.text("체험 통화를 모두 썼어요")
            body = LocaleStore.text("게스트는 {n}번까지 통화할 수 있어요.\n로그인하면 새 통화를 시작할 수 있어요.").replacingOccurrences(of: "{n}", with: "\(n)")
        case .turns:
            title = LocaleStore.text("여기까지가 체험이에요")
            body = LocaleStore.text("로그인하면 새 통화에서 대화하고 고백할 수 있어요.")
        }
        return guestWallBody(title: title, body: body)
    }

    private func guestWallBody(title: String, body: String) -> some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()

                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.bottom, 4)

                Text(title)
                    .font(.app(20, weight: .bold))
                    .foregroundStyle(.white)

                Text(body)
                    .font(.app(14))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                Button {
                    // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다.
                    authManager.signOut()
                } label: {
                    Text("로그인")
                        .font(.app(15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(AppTheme.accentBlue, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 40)
                .padding(.top, 10)

                Button("돌아가기") {
                    guestBlock = nil
                    onBack()
                }
                .font(.app(15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
                .padding(.top, 4)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }

    /// 턴을 다 쓴 뒤 결과가 나오기까지를 덮는 화면.
    ///
    /// 정산은 chat-svc 가 관계 4축을 재는 일이라 수십 초가 걸리기도 한다. 그 시간을
    /// 통화 화면으로 두면 아무 일도 안 일어나는 것처럼 보이고, 결과가 뜨는 순간에는
    /// 통화가 끝난 줄도 모른 채 화면이 바뀐다. 여기서 한 번 끊어 준다.
    private var wrapUpScreen: some View {
        ZStack {
            // 통화 화면을 완전히 가린다. 반투명으로 두면 뒤에서 영상이 계속 돌아
            // 통화가 끝난 것으로 안 읽힌다.
            Color.black.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Text("대화가 끝났어요")
                    .font(.app(24, weight: .bold))
                    .foregroundStyle(.white)
                Text(LocaleStore.text("{name} 님과의 {n}턴을 모두 썼어요.\n마음이 어떻게 움직였는지 확인하러 가요.").replacingOccurrences(of: "{name}", with: "\(character.name)").replacingOccurrences(of: "{n}", with: "\(Self.maxTurns)"))
                    .font(.app(15))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 40)
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white.opacity(0.7))
                    .padding(.top, 6)
                Text("결과를 정리하는 중…")
                    .font(.app(13))
                    .foregroundStyle(.white.opacity(0.4))
                Spacer()
                // 정산이 늦어도 갇히지 않게 한다. 결과는 다음에 들어와도 확인할 수 있다.
                Button("나중에 보기") {
                    wrappingUp = false
                    onBack()
                }
                .font(.app(15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
                .padding(.bottom, 36)
            }
        }
        .preferredColorScheme(.dark)
    }

    // 행동 바텀시트 — 탭 터치와 좌우 스와이프가 같은 선택 상태를 공유한다.
    private var actionSheet: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("특별 행동")
                        .font(.app(20, weight: .bold))
                        .foregroundStyle(.white)
                    Text("보고 싶은 순간을 골라보세요")
                        .font(.app(11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Button {
                    showActions = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("특별 행동 닫기")
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 5)

            // 여자친구 전이어도 탭·스와이프는 열린 때와 같다. 잠금은 구역마다 목록 위에 덮는다(actionCategoryPage).
            actionCategoryTabs

            TabView(selection: $selectedActionCategory) {
                ForEach(CallActionCategory.all) { category in
                    actionCategoryPage(category)
                        .tag(category.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.76))
    }

    private var actionCategoryTabs: some View {
        HStack(spacing: 0) {
            ForEach(CallActionCategory.all) { category in
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        selectedActionCategory = category.id
                    }
                } label: {
                    VStack(spacing: 0) {
                        Text(category.title)
                            .font(.app(13, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(
                                selectedActionCategory == category.id
                                    ? .white
                                    : .white.opacity(0.4)
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        Capsule()
                            .fill(
                                selectedActionCategory == category.id
                                    ? Color(red: 0.66, green: 0.55, blue: 1)
                                    : .clear
                            )
                            .frame(width: 28, height: 2)
                    }
                    .frame(height: 49)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedActionCategory == category.id ? .isSelected : [])
            }
        }
        .padding(.horizontal, 14)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.white.opacity(0.06))
                .frame(height: 1)
        }
    }

    private func actionCategoryPage(_ category: CallActionCategory) -> some View {
        let categoryActions = actions.filter { $0.actionCategory.id == category.id }

        return ZStack {
            if categoryActions.isEmpty {
                // 잠긴 빈 구역은 "준비 중" 대신 자물쇠만 보인다.
                if !actionsGirlfriendLocked {
                    actionCategoryEmptyState(category)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(categoryPageDescription(category, hasItems: true))
                            .font(.app(12))
                            .foregroundStyle(.white.opacity(0.46))
                            .padding(.horizontal, 2)

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12),
                            ],
                            spacing: 15
                        ) {
                            ForEach(categoryActions) { action in
                                Button {
                                    handleActionTap(action)
                                } label: {
                                    actionCard(action)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
                    .padding(.bottom, 30)
                }
                // 잠겼으면 목록은 흐리게 비치기만 한다. 눌리지도, 위아래로 넘어가지도 않는다.
                .blur(radius: actionsGirlfriendLocked ? 6 : 0)
                .opacity(actionsGirlfriendLocked ? 0.45 : 1)
                .allowsHitTesting(!actionsGirlfriendLocked)
            }

            if actionsGirlfriendLocked {
                actionSectionLock
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 여자친구 전 — 구역 하나에 큰 자물쇠 하나. 그 구역 목록 위에 덮는다.
    /// 탭은 받지 않아(allowsHitTesting false) 좌우 스와이프는 TabView 로 그대로 지나간다.
    private var actionSectionLock: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.fill")
                .font(.system(size: 46, weight: .semibold))
                .foregroundStyle(AppTheme.romancePink)
                .frame(width: 104, height: 104)
                .background(.black.opacity(0.45), in: Circle())
                .overlay { Circle().stroke(AppTheme.romancePink.opacity(0.35), lineWidth: 1) }
                .padding(.bottom, 6)
            Text(LocaleStore.text("여자친구가 되면 열려요"))
                .font(.app(18, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    /// 탭 머리말. 스페셜 탭의 기본 문구("더 많은 행동을 준비하고 있어요.")는 비었을 때의 말이라,
    /// 항목이 들어오면(원격 설정 `ios.private_actions_enabled` 가 켜졌을 때) 사서 소장하는 탭이라는 안내로 바꾼다.
    private func categoryPageDescription(_ category: CallActionCategory, hasItems: Bool) -> String {
        guard category.id == "private", hasItems else { return category.description }
        return LocaleStore.text("크레딧으로 열면 언제든 다시 볼 수 있어요.")
    }

    private func actionCategoryEmptyState(_ category: CallActionCategory) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: category.id == "private" ? "sparkles" : "hand.tap.fill")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Color(red: 0.71, green: 0.61, blue: 1))
                .frame(width: 58, height: 58)
                .background(.white.opacity(0.045), in: Circle())
                .padding(.bottom, 4)
            Text("아직 준비 중이에요")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
            Text(category.description)
                .font(.app(12))
                .foregroundStyle(.white.opacity(0.42))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func playActionAfterClosingSheet(_ action: CallAction) {
        // 카드 미리보기와 실제 플레이어가 동시에 디코더를 잡지 않도록 시트를 먼저 내린다.
        showActions = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            triggerAction(action)
        }
    }

    private func handleActionTap(_ action: CallAction) {
        // 여자친구가 되기 전에는 무엇을 눌러도 아무 일도 하지 않는다. 이유는 시트의 잠금막이 말한다.
        guard !actionsGirlfriendLocked, !action.isGirlfriendLocked else { return }
        guard action.isAvailableInApp else {
            showActions = false
            actionAccessMessage = LocaleStore.text("이 콘텐츠는 앱에서 이용할 수 없어요.")
            return
        }
        if action.locked != true, action.videoURL != nil {
            playActionAfterClosingSheet(action)
            return
        }
        showActions = false
        switch action.lockReason {
        case "identity_verification_required", "adult_required", "platform_restricted":
            actionAccessMessage = LocaleStore.text("이 콘텐츠는 앱에서 이용할 수 없어요.")
        case "purchase_required":
            pendingActionPurchase = action
        default:
            actionAccessMessage = LocaleStore.text("이 특별행동을 지금 열 수 없습니다. 잠시 후 다시 시도해 주세요.")
        }
    }

    private func purchasePendingAction() {
        guard !purchasingAction, let action = pendingActionPurchase,
              let cid = Int(character.id) else { return }
        purchasingAction = true
        Task {
            defer { purchasingAction = false }
            do {
                let purchased = try await CallActionAPI.purchase(
                    characterID: cid, action: action
                )
                let unlocked = action.unlocked(with: purchased.url)
                if let index = actions.firstIndex(where: { $0.assetRef == action.assetRef }) {
                    actions[index] = unlocked
                }
                pendingActionPurchase = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    triggerAction(unlocked)
                }
            } catch let error as CallActionAPIError {
                pendingActionPurchase = nil
                switch error.code {
                case "IDENTITY_VERIFICATION_REQUIRED", "ADULT_REQUIRED", "PLATFORM_RESTRICTED":
                    actionAccessMessage = LocaleStore.text("이 콘텐츠는 앱에서 이용할 수 없어요.")
                case "INSUFFICIENT_CREDIT":
                    actionCreditShort = true
                case "GIRLFRIEND_REQUIRED":
                    // 서버가 관계 단계로 막았다. 시트를 잠긴 모습으로 바꿔 둔다.
                    actionsGirlfriendLocked = true
                    actionAccessMessage = LocaleStore.text("여자친구가 되면 특별 행동이 열려요")
                default:
                    actionAccessMessage = error.localizedDescription
                }
            } catch {
                pendingActionPurchase = nil
                actionAccessMessage = LocaleStore.text("특별행동을 해금하지 못했습니다. 잠시 후 다시 시도해 주세요.")
            }
        }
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

    // 행동 카드: 시안처럼 가로가 조금 더 긴 미리보기와 우하단 가격을 쓴다.
    private func actionCard(_ action: CallAction) -> some View {
        VStack(spacing: 8) {
            ZStack {
                // 네모 안: 실제 영상의 첫 프레임을 모자이크(블러)로 가림.
                //
                // 여기서 영상을 '틀면' 안 된다. 행동은 캐릭터당 17개고 칸마다 플레이어가
                // 하나씩 붙는데, 통화 화면이 이미 물고 있는 플레이어까지 더하면 20개가
                // 넘는다. 그만큼의 디코더가 동시에 열리면 AVFoundation 이 서로의 큐를
                // 기다리다 멈추고, 메인 스레드까지 그 잠금에 걸려 화면 전체가 굳었다.
                // 어차피 blur 16 을 먹여 움직임은 보이지도 않으므로 정지 프레임이면 족하다.
                if let url = action.videoURL {
                    VideoThumbnailView(
                        resourceName: nil,
                        remoteURL: url,
                        hue: Double(action.id % 12) / 12
                    )
                    .blur(radius: action.locked == true ? 16 : 0)
                    .scaleEffect(action.locked == true ? 1.3 : 1)   // 블러 가장자리 투명 방지
                } else {
                    LinearGradient(
                        colors: [.gray.opacity(0.5), .black.opacity(0.6)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
                // 살짝 어둡게 + 픽셀 느낌 오버레이
                Color.black.opacity(0.18)

                // 우하단 가격 뱃지. 여자친구 전 잠금은 구역 자물쇠가 이미 말하므로 카드마다 또 붙이지 않는다.
                if !action.isGirlfriendLocked {
                    VStack(spacing: 0) {
                        Spacer()
                        HStack(spacing: 3) {
                            if action.needsPurchase {
                                // 사야 열리는 항목(스페셜 탭). 자물쇠와 가격을 함께 — "10 크레딧".
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text(LocaleStore.text("{n} 크레딧").replacingOccurrences(of: "{n}", with: "\(priceFor(action))"))
                            } else if action.locked == true {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9, weight: .bold))
                            } else if action.isPaid, action.owned != true {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("\(priceFor(action))")
                            } else {
                                Text("무료")
                            }
                        }
                        .font(.app(12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            action.locked == true || (action.isPaid && action.owned != true)
                                ? Color.black.opacity(0.5) : Color.green.opacity(0.65),
                            in: Capsule()
                        )
                        .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(8)
                    }
                }
            }
            .aspectRatio(1.35, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 17))
            .overlay {
                RoundedRectangle(cornerRadius: 17)
                    .stroke(.white.opacity(0.1), lineWidth: 1)
            }

            // 하단: 행동 이름
            Text(action.label)
                .font(.app(13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity)
    }

    // 서버 app_config(price.call_action_cost)가 원본. 행동별 차등이 필요해지면 키를 늘린다.
    private func priceFor(_ action: CallAction) -> Int {
        action.creditPrice ?? PricingConfig.value("call_action_cost")
    }

    /// 재도전 — 턴과 고백 기록을 비우고 새 통화 세션으로 처음부터 다시 한다.
    private func restartConversation() {
        dictationSendTask?.cancel()
        dictationSendTask = nil
        dictationCountdown = nil
        gate.stop()
        voice.endListening()
        voice.close()
        voice.setDictating(false)
        isDictating = false
        nextStageRefreshGeneration += 1
        nextStageAfterSuccess = nil
        invalidateOpening()
        openingStarted = false
        activePacer?.reset()
        activePacer = nil
        subtitleTurn.complete()
        provisionalSubtitle = nil
        subtitlePresenting = false
        turnSeq += 1
        messages.removeAll()
        affinity = nil
        affinityDelta = nil
        affinityDeltaTask?.cancel()
        replyHistory.beginTurn()
        nextMessageID = 1
        didConfess = false
        queuedResponses.removeAll()
        pendingResponses.removeAll()
        pickedFor = nil
        input = ""
        callID = nil
        callRecovery = nil
        billingTask?.cancel()
        billingTask = nil
        billing = nil
        creditBlock = nil
        creditRetryNotice = nil
        resumingCall = false
        runClosed = false
        let generation = openingGeneration.token
        openingTask = Task { @MainActor in
            await startCallSession()
            guard callID != nil, openingGeneration.accepts(generation) else { return }
            await loadGreetingIfNeeded(generation: generation)
        }
    }

    /// 서버 통화 행을 만든 뒤에만 메시지와 고백을 허용한다.
    private func startCallSession() async {
        guard callID == nil else { return }
        guard let cid = Int(character.id) else {
            callRecovery = .start
            errorMessage = LocaleStore.text("통화를 시작하지 못했어요.")
            return
        }
        callRecovery = nil
        Track.callStart(characterID: character.id, stage: activeStage?.index ?? 0)
        do {
            let startedID: Int
            var resumed = false
            var startedBilling: CallBilling?
            // 모닝콜처럼 다른 API 가 연 통화는 이용권을 모른다. 바로 한 번 물어 알아낸다.
            var billingUnknown = false
            if let initialCallID, !hasUsedInitialCall {
                startedID = initialCallID
                hasUsedInitialCall = true
                billingUnknown = RelationshipStage.isGirlfriend(character.id)
            } else {
                let started = try await CallSessionAPI.start(characterID: cid)
                startedID = started.callID
                resumed = started.resumed == true
                startedBilling = started.billing
            }
            if resumed {
                // 나갔던 판으로 돌아왔다. 첫 마디는 이미 들었고 지난 대화는 서버 전사가 정본이다.
                // callID 보다 먼저 세워 둬야 callID 를 기다리던 첫 마디 요청이 물러난다.
                resumingCall = true
            }
            callID = startedID
            billing = startedBilling
            creditBlock = nil
            if resumed { await restoreCall(startedID) }
            startVoiceGate()
            startBillingTicker(tickNow: billingUnknown)
            errorMessage = nil
        } catch CallSessionError.insufficientCredit(let shortage) {
            // 다시 시도해도 같은 벽이다. 일반 오류 창 대신 얼마가 모자란지와 충전 길을 보여 준다.
            callRecovery = nil
            withAnimation(.easeOut(duration: 0.2)) { creditBlock = .start(shortage) }
            AppTrace.send("통화 시작 크레딧 부족 필요=\(shortage.required ?? -1) 보유=\(shortage.available ?? -1)")
        } catch CallSessionError.voiceLanguageUnavailable(let locale, let available) {
            // 다시 시도해도 같은 409 다. 목소리가 있는 언어로 바꿔 걸게 한다.
            callRecovery = nil
            voiceLanguageBlock = VoiceLanguageBlock(locale: locale, available: available)
            AppTrace.send("통화 언어 목소리 없음 locale=\(locale) available=\(available)")
        } catch CallSessionError.guestLimitReached(let limit) {
            // 재시도로 풀릴 일이 아니다. "다시 시도해 주세요" 를 띄우면 눌러도 계속
            // 같은 벽에 부딪힌다 — 무엇을 하면 되는지를 말해야 한다.
            callRecovery = nil
            guestBlock = .calls(limit)
            AppTrace.send("게스트 통화 한도 도달 \(limit)회")
        } catch {
            callRecovery = .start
            errorMessage = error.localizedDescription
            AppTrace.record(error, context: "통화 시작 cid=\(cid)")
        }
    }

    /// 이어하기 — `GET /calls/{id}` 의 전사·호감도로 화면을 되살린다.
    ///
    /// 내 발화 수가 곧 `usedTurns` 라 남은 턴도 같이 맞춰진다. 펼치기에는 마지막 턴만 담는다.
    /// 전사를 못 받아도(chat-svc 일시 장애) 통화는 이어진다 — 입력부터 받는다.
    /// run 이 더 받을 수 없으면(남은 턴 0·RESOLVING·닫힘) 입력을 닫고 고백만 남긴다.
    private func restoreCall(_ id: Int) async {
        guard let detail = try? await CallSessionAPI.detail(callID: id),
              let session = detail.session,
              callID == id else { return }
        let rows = session.messages.filter {
            ($0.role == "user" || $0.role == "character")
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let lastTurn = rows.last?.turnNo
        replyHistory.beginTurn()
        var restored: [ChatMessage] = []
        for row in rows {
            let message = ChatMessage(
                id: nextMessageID,
                fromMe: row.role == "user",
                text: row.text.trimmingCharacters(in: .whitespacesAndNewlines),
                kind: .call
            )
            nextMessageID += 1
            restored.append(message)
            if row.turnNo == lastTurn {
                replyHistory.record(messageID: message.id, fromMe: message.fromMe)
            }
        }
        messages = restored
        // 다음 평가가 오기 전까지 게이지가 0 으로 떨어져 보이지 않게, 이 판의 점수로 채운다.
        affinity = session.affinity?.streamAffinity ?? RecentCallAffinity.affinity(for: id)
        if let affinity { RecentCallAffinity.remember(affinity, for: id) }
        affinityDelta = nil
        if session.turnsRemaining == 0 || session.runStatus != "ACTIVE" {
            runClosed = true
        }
        // 턴을 다 쓴 판으로 돌아왔으면 고백만 남았다 — 평소 마지막 턴 뒤처럼 묻는다.
        finishIfTurnsExhausted()
    }

    private func retryFailedCallOperation() {
        let recovery = callRecovery
        callRecovery = nil
        errorMessage = nil
        switch recovery {
        case .start:
            let generation = openingGeneration.token
            openingTask?.cancel()
            openingStarted = false
            openingTask = Task { @MainActor in
                await startCallSession()
                guard callID != nil, openingGeneration.accepts(generation) else { return }
                await loadGreetingIfNeeded(generation: generation)
            }
        case .finish:
            finishConversation()
        case nil:
            break
        }
    }

    /// 판정 없이 판을 닫고 나간다. **여자친구 자유 통화만** 쓴다.
    ///
    /// 미션 통화는 이제 닫지 않는다(`leaveKeepingRun`). 예전에는 나가면 도전이 끝났는데,
    /// 웹은 이어하기로 판을 남기고 있었고 앱만 매번 처음부터였다. 새로 하고 싶을 때는
    /// 스테이지 화면의 "처음부터 다시"가 판을 닫는다.
    ///
    /// 서버 응답을 기다리지 않는다. 나가는 동작이 네트워크에 매달리면 안 되고,
    /// 닫히지 않아도 다음 진입에서 이어질 뿐 데이터가 깨지지는 않는다.
    private func leaveWithoutSettling() {
        if let id = callID {
            Task { await CallSessionAPI.abandon(callID: id) }
        }
        onBack()
    }

    /// 미션 통화에서 나간다. **판은 닫지 않는다** — 다시 들어오면 같은 판으로 돌아와
    /// 남은 턴·호감도·지난 대화를 잇는다(웹 `callApi.leave` 와 같다).
    ///
    /// `leave` 는 서버 타임라인에 이탈을 남길 뿐이라 유실돼도 괜찮다. 기다리지 않는다.
    private func leaveKeepingRun() {
        if let id = callID {
            Task { await CallSessionAPI.leave(callID: id) }
        }
        onBack()
    }

    // MARK: - 통화 크레딧

    /// 충전 시트. `body` 의 수식어 사슬이 길어 따로 둔다.
    private func withCreditLifecycle<Content: View>(_ content: Content) -> some View {
        content
            .sheet(isPresented: $showCallRecharge) {
                CreditRechargeSheet(
                    onGranted: { _ in
                        // 충전이 끝났다. 시트를 내리고 바로 다시 확인한다 — 막이 걷히는 것이 곧 완료 표시다.
                        showCallRecharge = false
                        retryAfterCredit()
                    },
                    onClose: { showCallRecharge = false }
                )
            }
            .onChange(of: creditBlock) { _, block in
                if block != nil { camera.stop() }
            }
            .alert(
                LocaleStore.text("이 언어로는 아직 통화할 수 없어요"),
                isPresented: Binding(
                    get: { voiceLanguageBlock != nil },
                    set: { if !$0 { voiceLanguageBlock = nil } }
                )
            ) {
                if let target = CallVoiceLanguage.suggestion(from: voiceLanguageBlock?.available ?? []) {
                    Button(LocaleStore.text("{lang}(으)로 바꾸고 통화하기").replacingOccurrences(of: "{lang}", with: target.name)) {
                        switchVoiceLanguageAndRetry(to: target.appLocale)
                    }
                }
                Button(LocaleStore.text("돌아가기"), role: .cancel) {
                    voiceLanguageBlock = nil
                    onBack()
                }
            } message: {
                if let target = CallVoiceLanguage.suggestion(from: voiceLanguageBlock?.available ?? []) {
                    Text(LocaleStore.text("{name}은(는) 아직 지금 언어로 말하지 못해요. {lang}(으)로 바꾸면 바로 통화할 수 있어요.")
                        .replacingOccurrences(of: "{name}", with: character.name)
                        .replacingOccurrences(of: "{lang}", with: target.name))
                } else {
                    Text(LocaleStore.text("{name}은(는) 아직 지금 언어로 말하지 못해요.")
                        .replacingOccurrences(of: "{name}", with: character.name))
                }
            }
    }

    /// 목소리가 있는 언어로 앱·계정 언어를 바꾸고 통화를 다시 연다. 설정 화면의 언어 선택과 같은 길이다 —
    /// 다음 `start` 의 `prepareForNewCall` 이 이 저장을 기다린 뒤 계정 대화 언어를 맞춘다.
    private func switchVoiceLanguageAndRetry(to appLocale: String) {
        voiceLanguageBlock = nil
        LocaleStore.preferred = appLocale
        let save = MemberAPI.enqueuePreferences(preferredLocale: appLocale)
        Task {
            TermsCache.shared.activateLocale(LocaleStore.preferred)
            await TermsCache.shared.refresh()
            try? await save.value
        }
        callRecovery = .start
        retryFailedCallOperation()
    }

    /// 다음 1분을 미리 사는 순환을 (다시) 건다.
    ///
    /// `tickNow` 는 이용권을 모르는 통화(모닝콜이 연 판)에서 첫 확인을 바로 하라는 뜻이다.
    private func startBillingTicker(tickNow: Bool = false) {
        billingTask?.cancel()
        billingTask = nil
        guard let id = callID, creditBlock == nil else { return }
        guard tickNow || CallBillingSchedule.nextDelay(for: billing, now: Date()) != nil else { return }
        billingTask = Task { @MainActor in
            await runBillingLoop(callID: id, tickNow: tickNow)
        }
    }

    /// 이용권이 끝나기 5초 전에 tick 을 부른다. 실패하면 15초마다 다시 묻는다.
    /// 402 면 소진 상태로 넘어가고 순환을 멈춘다 — 충전 뒤 `retryAfterCredit` 이 다시 건다.
    private func runBillingLoop(callID id: Int, tickNow: Bool) async {
        var lastTickFailed = false
        var first = tickNow
        while !Task.isCancelled {
            if !first {
                guard let delay = CallBillingSchedule.nextDelay(
                    for: billing, now: Date(), lastTickFailed: lastTickFailed
                ) else { return }
                do {
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                } catch {
                    return
                }
            }
            first = false
            guard !Task.isCancelled, callID == id, creditBlock == nil else { return }
            switch await CallSessionAPI.tick(callID: id) {
            case .billed(let next, _):
                guard !Task.isCancelled, callID == id else { return }
                lastTickFailed = false
                billing = next.isMetered ? next : nil
                if !next.isMetered { return }
            case .insufficient:
                guard !Task.isCancelled, callID == id else { return }
                enterCreditExhausted()
                return
            case .failed:
                lastTickFailed = true
            }
        }
    }

    /// 크레딧이 떨어졌다. 통화가 받는 것과 내는 것을 전부 멈춘다.
    ///
    ///     받아쓰기·마이크    판정기를 끄고 구간을 닫는다
    ///     캐릭터 목소리      게이트웨이 대기열을 버리고 음소거(stopSpeech)
    ///     입력·전송          막이 덮고, 입력창·버튼도 잠근다
    ///     진행 중인 답       받던 턴을 끊고 흐르던 자막을 걷는다
    private func enterCreditExhausted() {
        guard creditBlock == nil else { return }
        AppTrace.send("통화 크레딧 소진 — 입력·응답 정지")
        withAnimation(.easeOut(duration: 0.2)) { creditBlock = .exhausted }
        creditRetryNotice = nil
        billingTask?.cancel()
        billingTask = nil

        dictationSendTask?.cancel()
        dictationSendTask = nil
        dictationCountdown = nil
        gate.stop()
        if isDictating { voice.setDictating(false) }
        isDictating = false
        dictated = ""
        voice.endListening()

        stopSpeech()
        sendTask?.cancel()
        sendTask = nil
        invalidateOpening()
        hideReplySuggestions()
        inputFocused = false

        activePacer?.reset()
        activePacer = nil
        provisionalSubtitle = nil
        removeMessages(ids: subtitleTurn.cancel())
        subtitlePresenting = false
        turnSeq += 1
    }

    /// 충전 뒤(또는 막의 [다시 시도]) 다시 확인한다. 통과하면 막을 걷고 통화를 잇는다.
    private func retryAfterCredit() {
        guard let block = creditBlock, !creditRetrying else { return }
        creditRetrying = true
        creditRetryNotice = nil
        switch block {
        case .start:
            // 통화 행이 아직 없다. 시작부터 다시 — 첫 마디도 그 뒤에 청한다.
            let generation = openingGeneration.token
            openingTask?.cancel()
            openingStarted = false
            openingTask = Task { @MainActor in
                await startCallSession()
                creditRetrying = false
                if creditBlock != nil {
                    creditRetryNotice = LocaleStore.text("아직 크레딧이 부족해요")
                }
                guard callID != nil, openingGeneration.accepts(generation) else { return }
                await loadGreetingIfNeeded(generation: generation)
            }
        case .exhausted:
            guard let id = callID else {
                creditRetrying = false
                return
            }
            Task { @MainActor in
                let result = await CallSessionAPI.tick(callID: id)
                creditRetrying = false
                guard callID == id else { return }
                switch result {
                case .billed(let next, _):
                    billing = next.isMetered ? next : nil
                    resumeAfterCredit()
                case .insufficient:
                    creditRetryNotice = LocaleStore.text("아직 크레딧이 부족해요")
                case .failed:
                    creditRetryNotice = LocaleStore.text("확인하지 못했어요. 잠시 후 다시 시도해 주세요.")
                }
            }
        }
    }

    /// 막을 걷고 통화를 다시 돌린다. 마이크·다음 tick·(못 들었으면) 첫 마디.
    private func resumeAfterCredit() {
        withAnimation(.easeOut(duration: 0.2)) { creditBlock = nil }
        creditRetryNotice = nil
        startVoiceGate()
        startBillingTicker()
        if messages.isEmpty, !resumingCall {
            openingStarted = false
            let generation = openingGeneration.token
            openingTask = Task { @MainActor in
                await loadGreetingIfNeeded(generation: generation)
            }
        }
    }

    /// 크레딧 막. 통화 시작이 막혔을 때와 통화 중 떨어졌을 때 할 말만 다르다.
    private func creditWall(_ block: CreditBlock) -> some View {
        let title: String
        let detail: String
        let exitTitle: String
        switch block {
        case .start:
            title = LocaleStore.text("크레딧이 부족해요")
            detail = LocaleStore.text("충전하면 바로 통화할 수 있어요.")
            exitTitle = LocaleStore.text("돌아가기")
        case .exhausted:
            title = LocaleStore.text("크레딧이 모두 소진됐어요")
            detail = LocaleStore.text("충전하면 바로 통화할 수 있어요.")
            exitTitle = LocaleStore.text("통화 종료")
        }
        return ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()

                Image(systemName: "diamond.fill")
                    .font(.system(size: 38, weight: .regular))
                    .foregroundStyle(AppTheme.romancePink)
                    .padding(.bottom, 4)

                Text(title)
                    .font(.app(20, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                Text(detail)
                    .font(.app(14))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                if let creditRetryNotice {
                    Text(creditRetryNotice)
                        .font(.app(12, weight: .semibold))
                        .foregroundStyle(Self.warmOrange)
                        .multilineTextAlignment(.center)
                }

                if AppConfig.creditPurchaseEnabled {
                    Button {
                        showCallRecharge = true
                    } label: {
                        Text(LocaleStore.text("충전하기"))
                            .font(.app(15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(AppTheme.romancePink, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 40)
                    .padding(.top, 10)
                }

                Button {
                    retryAfterCredit()
                } label: {
                    HStack(spacing: 6) {
                        if creditRetrying { ProgressView().tint(.white) }
                        Text(LocaleStore.text("다시 시도"))
                    }
                    .font(.app(15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(creditRetrying)
                .padding(.horizontal, 40)
                .padding(.top, AppConfig.creditPurchaseEnabled ? 0 : 10)

                Button(exitTitle) {
                    switch block {
                    case .start:
                        creditBlock = nil
                        onBack()
                    case .exhausted:
                        if RelationshipStage.isGirlfriend(character.id) {
                            leaveWithoutSettling()
                        } else {
                            leaveKeepingRun()
                        }
                    }
                }
                .font(.app(15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
                .padding(.top, 4)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }

    /// 마이크 버튼. 누르면 듣고, 다시 누르면 멈춰 인식한 문장을 입력창에 붙인다.
    ///
    /// 입력창을 덮어쓰지 않고 뒤에 잇는다 — 치다 만 문장이 있는데 말로 보태는
    /// 경우가 있고, 그때 앞부분이 사라지면 다시 쳐야 한다.
    /// 받아쓴 글을 입력창과 **따로** 보여 준다.
    ///
    /// 왜 따로인가 — 인식은 틀린다. 바로 입력창에 넣으면 틀린 글이 손으로 치던 것과
    /// 섞이고, 다시 하려면 지우고 시작해야 한다. 여기서 확인하고 넣을지 정한다.
    ///
    /// 세 상태가 한 자리에 산다. 듣는 중(자라는 글) · 다 됨(넣기/다시) · 못 알아들음.
    @ViewBuilder
    private var dictationPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: isDictating ? "waveform" : "text.quote")
                    .font(.system(size: 11, weight: .bold))
                    .symbolEffect(.variableColor.iterative, isActive: isDictating)
                Text(isDictating ? "듣는 중" : LocaleStore.text("이렇게 들었어요"))
                    .font(.app(12, weight: .bold))
                Spacer(minLength: 0)
                if let dictationCountdown {
                    Text(LocaleStore.text("{n}초 뒤 자동 전송").replacingOccurrences(of: "{n}", with: "\(dictationCountdown)"))
                        .font(.app(11, weight: .semibold))
                        .foregroundStyle(AppTheme.romancePink)
                }
                if !isDictating {
                    Button {
                        dictationSendTask?.cancel()
                        dictationSendTask = nil
                        dictationCountdown = nil
                        dictated = ""
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 22, height: 22)
                    }
                    .accessibilityLabel("받아쓴 글 지우기")
                }
            }
            .foregroundStyle(isDictating ? AppTheme.romancePink : .white.opacity(0.6))

            Text(dictated.isEmpty ? (isDictating ? "말씀하세요" : LocaleStore.text("못 알아들었어요")) : dictated)
                .font(.app(15))
                .foregroundStyle(dictated.isEmpty ? .white.opacity(0.4) : .white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                // 자라는 동안 줄이 늘었다 줄었다 하면 화면이 튄다. 최소 높이를 준다.
                .frame(minHeight: 22, alignment: .leading)

            // 듣는 동안에는 버튼을 감춘다. 아직 끝나지 않은 글을 넣게 하면
            // 반쪽짜리 문장이 입력창에 들어간다.
            if !isDictating {
                HStack(spacing: 8) {
                    Button {
                        dictated = ""
                        isDictating = true
                        voice.setDictating(true)
                    } label: {
                        Label("다시", systemImage: "arrow.counterclockwise")
                            .font(.app(13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        dictationSendTask?.cancel()
                        dictationSendTask = nil
                        dictationCountdown = nil
                        appendDictation()
                    } label: {
                        Label("넣기", systemImage: "arrow.down.doc")
                            .font(.app(13, weight: .bold))
                            .foregroundStyle(dictated.isEmpty ? .white.opacity(0.35) : .black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(
                                dictated.isEmpty ? AnyShapeStyle(.white.opacity(0.12))
                                                 : AnyShapeStyle(AppTheme.romancePink),
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                    }
                    .disabled(dictated.isEmpty)
                }
            }
        }
        .padding(12)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(isDictating ? AppTheme.romancePink.opacity(0.5) : .white.opacity(0.12), lineWidth: 1)
        }
        .animation(.easeOut(duration: 0.15), value: isDictating)
        .animation(.easeOut(duration: 0.12), value: dictated)
    }

    /// 받아쓴 글을 입력창에 넣는다. 손으로 치던 것이 있으면 뒤에 잇는다.
    /// 판정기를 켜고, 그 판정으로 받아쓰기 구간을 여닫는다.
    ///
    /// 회선이 아직 안 섰으면 열어 봐야 소리가 안 올라간다 — 그 순간은 건너뛰고
    /// 다음 판정을 기다린다(판정기는 0.1초마다 다시 본다).
    private func startVoiceGate() {
        // startCall이 계정 대화 언어를 동기화한 뒤의 선택값을 사용한다.
        voice.setAsrLanguage(LocaleStore.contentLocale(for: LocaleStore.preferred))
        gate.onOpen = {
            guard voice.isConnected, !isDictating else { return }
            dictated = ""
            isDictating = true
            voice.setDictating(true)
        }
        gate.onClose = {
            guard isDictating else { return }
            isDictating = false
            voice.setDictating(false)
            // 확정 문장은 ctrl 채널로 곧 온다(onTranscript, final=true).
            // 전송 판단은 그때 한다 — 여기서는 구간만 닫는다.
        }

        // 권한은 통화 시작 전에 확인한다. 텍스트 모드 진입 시 반복 경고하지 않는다.
        guard AVAudioApplication.shared.recordPermission == .granted else {
            gate.setMuted(true)
            return
        }
        voice.beginListening()
        gate.start()
    }

    /// 확정된 받아쓰기를 자동으로 보낸다.
    ///
    /// 보내지 않는 경우가 셋이다.
    ///
    ///     빈 자막          소음뿐이던 구간이다. 오류가 아니므로 조용히 넘긴다
    ///     너무 짧은 구간    기침·부딪힘. 판정기가 길이를 기억한다
    ///     치던 글이 있음    반쯤 쓴 문장이 제멋대로 나가면 안 된다 — 뒤에 붙여만 둔다
    ///
    /// 보낼 때는 **기존 전송 경로를 그대로 탄다.** 게스트 한도 같은 문지기가 자판으로
    /// 칠 때와 똑같이 걸려야 한다.
    private func autoSendDictation() {
        let said = dictated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty else {
            return
        }
        // 짧은 발화는 전송하지 않더라도 인식 결과를 지우지 않는다.
        // 바로 비워 버리면 사용자는 "이렇게 들었어요" 패널이 뜨지 않았다고 느낀다.
        // 결과를 남겨 다시 듣기/넣기를 선택할 수 있게 한다.
        guard gate.lastSpeechWasLongEnough() else {
            dictationCountdown = nil
            dictationSendTask = nil
            return
        }
        guard input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appendDictation()
            return
        }
        dictated = ""
        input = said
        sendMessage()
    }

    private func appendDictation() {
        let said = dictated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty else { return }
        let base = input.trimmingCharacters(in: .whitespacesAndNewlines)
        input = base.isEmpty ? said : base + " " + said
        dictated = ""
        inputFocused = true
    }

    private func finishConversation() {
        guard result == nil, !finishing, !isSending, !subtitlePresenting else { return }
        hideReplySuggestions()
        finishing = true

        #if DEBUG
        if isConfessionSuccessDemo {
            finishConfessionSuccessDemo()
            return
        }
        #endif

        // 앱이 아는 건 고백했는지뿐이다. 판정은 서버가 한다 — chat-svc 가 run 을
        // finalize 하면서 4축을 평가해 챕터를 PASSED/FAILED 로 확정하고, 그 값이
        // 종료 응답의 mission_cleared 로 돌아온다. 앱의 추측은 서버가 아무 말도
        // 안 할 때(구 응답·오프라인)만 쓴다.
        let guess = didConfess

        guard let id = callID else {
            finishing = false
            callRecovery = .start
            errorMessage = LocaleStore.text("통화 기록이 없어 결과를 저장할 수 없어요. 다시 시도해 주세요.")
            return
        }

        Task {
            do {
                let outcome = try await CallSessionAPI.end(callID: id, missionCleared: guess)
                let cleared = outcome.missionCleared ?? guess
                // 정산이 쓴 마지막 대사. 판정과 같은 자리에서 나온 말이라
                // 결과 화면과 어긋나지 않는다.
                if let line = outcome.finalDialogue, !line.isEmpty {
                    beginSubtitleTurn()
                    turnSeq += 1
                    let finalTurn = turnSeq
                    subtitlePresenting = true
                    _ = await presentCanonicalSubtitle(line, turn: finalTurn)
                }
                if let stage = outcome.stage {
                    RelationshipStage.apply(characterID: character.id, stage: stage)
                }
                resultVideoURL = outcome.resultVideoURL.flatMap(URL.init(string:))
                callID = nil
                callRecovery = nil
                let completedStage = outcome.missionStage ?? activeStage?.index ?? 0
                nextStageRefreshGeneration += 1
                let refreshGeneration = nextStageRefreshGeneration
                nextStageAfterSuccess = nil
                settle(cleared: cleared)
                if cleared {
                    await refreshNextStage(
                        after: completedStage,
                        generation: refreshGeneration
                    )
                }
            } catch {
                // 같은 id 를 보존한다. 응답만 유실됐어도 종료 API 가 멱등이라 안전하다.
                finishing = false
                callRecovery = .finish
                errorMessage = LocaleStore.text("결과 저장에 실패했어요. 다시 시도하면 같은 통화를 안전하게 정산해요.")
                AppTrace.record(error, context: "통화 종료 callID=\(id) cleared=\(guess)")
            }
        }
    }

    #if DEBUG
    /// 고백 직전의 실제 통화 UI를 만든 뒤 확인창을 잠깐 보여 주고 같은 성공 경로를 탄다.
    @MainActor
    private func prepareConfessionSuccessDemo() async {
        callID = -1
        messages = [
            ChatMessage(id: 1, fromMe: true, text: "오늘 같이 있어서 정말 좋았어요.", kind: .call),
            ChatMessage(id: 2, fromMe: false, text: "저도요. 오늘 시간이 너무 빨리 간 것 같아요.", kind: .call)
        ]
        nextMessageID = 3

        try? await Task.sleep(for: .milliseconds(1_200))
        guard !Task.isCancelled else { return }
        showConfessConfirm = true

        // 녹화에서는 실제 버튼을 누른 것처럼 확인창을 충분히 보여 준 뒤 진행한다.
        try? await Task.sleep(for: .milliseconds(1_850))
        guard !Task.isCancelled else { return }
        showConfessConfirm = false
        try? await Task.sleep(for: .milliseconds(220))
        guard !Task.isCancelled else { return }
        confess()
    }

    /// 서버가 돌려주는 마지막 수락 대사를 재현하고, 이후에는 운영 성공 화면을 그대로 쓴다.
    private func finishConfessionSuccessDemo() {
        Task { @MainActor in
            beginSubtitleTurn()
            turnSeq += 1
            let finalTurn = turnSeq
            subtitlePresenting = true
            _ = await presentCanonicalSubtitle(
                "저도 같은 마음이었어요. 우리, 오늘부터 진짜 만나 볼래요?",
                turn: finalTurn
            )
            try? await Task.sleep(for: .milliseconds(850))
            guard !Task.isCancelled else { return }
            finishing = false
            result = .success
        }
    }
    #endif

    private func refreshNextStage(after completedStage: Int, generation: Int) async {
        do {
            guard let cid = Int(character.id) else { throw URLError(.badURL) }
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            let catalog = try CallStageCatalog(validating: detail)
            guard generation == nextStageRefreshGeneration else { return }
            RelationshipStage.apply(characterID: character.id, detail: detail)
            nextStageAfterSuccess = catalog.nextPlayable(after: completedStage)
        } catch {
            guard generation == nextStageRefreshGeneration else { return }
            nextStageAfterSuccess = nil
            AppTrace.record(error, context: "다음 스테이지 새로고침 cid=\(character.id)")
        }
    }

    /// 판정이 정해졌다. 결과 화면으로 넘긴다.
    private func settle(cleared: Bool) {
        Track.callResult(characterID: character.id, success: cleared, turns: usedTurns)
        result = cleared ? .success : .fail
        finishing = false
    }

    /// 고백은 통화의 클라이맥스라 항상 떠 있으면 무게가 없어진다.
    private var inputBar: some View {
        // 입력 중에는 옆 버튼을 접고 그 폭을 입력창이 다 차지한다(대표 지시 2026-10-21).
        // 키보드를 내리면 버튼이 돌아온다. 접고 펴는 움직임은 body 의 inputFocused 애니메이션이 맡는다.
        HStack(alignment: .bottom, spacing: 8) {
            if !inputFocused {
                // 자막 켜고 끄기.
                //
                // 예전에는 이 버튼이 자막을 켜고 키보드를 올리기만 했다. 끄는 자리가
                // 어디에도 없어서 아이콘은 자막이라고 말하는데 눌러도 자막이 안 꺼졌다.
                // 키보드는 바로 옆 입력창을 누르면 올라오므로 이 버튼은 아이콘이
                // 말하는 일만 한다.
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showChatLog.toggle() }
                } label: {
                    Image(systemName: showChatLog ? "captions.bubble.fill" : "captions.bubble")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(showChatLog ? 1 : 0.5))
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(showChatLog ? 0.15 : 0.06), in: Circle())
                        .overlay {
                            Circle().stroke(.white.opacity(showChatLog ? 0.2 : 0.12), lineWidth: 1)
                        }
                }
                .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))

                // 누르면 듣고, 다시 누르면 멈춰 입력창에 채운다. 바로 보내지
                // 않는 이유는 잘못 들은 문장이 열 턴 중 하나를 먹기 때문이다 —
                // 사람이 눈으로 확인하고 보낸다.
                // 마이크 음소거. **받아쓰기 시작 버튼이 아니다** — 구간을 여닫는 것은
                // 판정기(VoiceGate)가 하고, 이 버튼은 그 판정기를 통째로 껐다 켠다.
                // 분홍이면 듣는 중, 회색 빗금이면 꺼둔 것이다.
                Button {
                    guard AVAudioApplication.shared.recordPermission == .granted else {
                        showMicrophoneSettings = true
                        return
                    }
                    if gate.muted { startVoiceGate() }
                    withAnimation(.easeOut(duration: 0.15)) { gate.setMuted(!gate.muted) }
                } label: {
                    Image(systemName: gate.muted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(gate.muted ? .white.opacity(0.15) : AppTheme.romancePink, in: Circle())
                        .overlay { Circle().stroke(gate.muted ? .white.opacity(0.2) : .clear, lineWidth: 1) }
                        .scaleEffect(isDictating ? 1.06 : 1)
                }
                .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))
                .disabled(turnsExhausted || creditBlock != nil)
                .accessibilityLabel(gate.muted ? "마이크 켜기" : LocaleStore.text("마이크 끄기"))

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
                .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))

                // 갈아입기 — **여자친구일 때만.**
                //
                // 아직 단계를 오르는 중이면 이 통화가 어느 단계에 도전하는지가 곧
                // 미션이다. 도중에 갈아입게 하면 1단계에 도전하다 3단계로 건너뛸 수
                // 있어 단계 자체가 무의미해진다. 다 오른 뒤에야 단계는 '관문'이
                // 아니라 '오늘 어디서 만날까'가 되고, 그때 비로소 바꿀 것이 된다.
                //
                // 고를 게 둘 이상일 때만 낸다. 세트가 하나뿐인 캐릭터에게 버튼만
                // 띄우면 눌렀을 때 바꿀 것이 없어 고장으로 읽힌다.
                if RelationshipStage.isGirlfriend(character.id),
               wardrobe.filter(\.unlocked).count > 1 {
                    Button {
                        showWardrobe = true
                    } label: {
                        Image(systemName: "tshirt.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.15), in: Circle())
                            .overlay { Circle().stroke(.white.opacity(0.2), lineWidth: 1) }
                    }
                    .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))
                }
            }

            // 턴을 다 쓰면 왜 못 쓰는지를 자리표시자가 대신 말한다. 그냥 비활성만 하면
            // 입력이 안 먹는 이유를 알 수 없어 고장으로 읽힌다.
            //
            // axis: .vertical — 길게 치면 캡슐이 개행되며 위로 자란다(최대 5줄).
            TextField(
                turnsExhausted
                    ? LocalizedStringKey(LocaleStore.text("{n}턴을 모두 썼어요 · 고백만 남았어요").replacingOccurrences(of: "{n}", with: "\(Self.maxTurns)"))
                    : LocalizedStringKey("메시지 입력..."),
                text: $input,
                axis: .vertical
            )
                .font(.app(14))
                .foregroundStyle(.white)
                .lineLimit(1 ... 5)
                .focused($inputFocused)
                // 리턴키로도 보낸다. 여러 줄 입력에서는 onSubmit 이 안 오고 개행이
                // 들어오므로, 끝에 붙은 개행을 전송 신호로 읽는다. 줄이 길어질 때
                // 자라는 건 자동 줄바꿈이 맡으니 수동 개행을 잃어도 아쉽지 않다.
                .onChange(of: input) { _, text in
                    guard text.hasSuffix("\n") else { return }
                    input = String(text.dropLast())
                    if canSend { sendMessage() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                // 흰 반투명이면 밝은 영상 위에서 흰 글씨가 묻힌다. 배경을 어둡게 깔아
                // 뒤에 무엇이 나오든 글씨가 서게 한다.
                .background(.black.opacity(turnsExhausted ? 0.35 : 0.6), in: RoundedRectangle(cornerRadius: 22))
                .overlay { RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.25), lineWidth: 1) }
                // 말하는 중에도 칠 수 있어야 한다. `.disabled` 가 걸린 TextField 는
                // 탭해도 포커스가 안 잡혀서 키보드가 아예 안 올라온다 — 통화 중엔
                // isResponsePlaying 이 대부분 참이라 사실상 늘 잠겨 있었다.
                // 막아야 하는 건 '보내기'지 '치는 것'이 아니다.
                // 크레딧이 떨어졌을 때는 예외다 — 그때는 치는 것도 막는다.
                .disabled(turnsExhausted || creditBlock != nil)

            Button(action: sendMessage) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(canSend ? AppTheme.romancePink : .white.opacity(0.2), in: Circle())
            }
            .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))
            .disabled(!canSend)
        }
    }

    private var replySuggestionBar: some View {
        HStack {
            if repliesLoading {
                HStack(spacing: 7) {
                    ProgressView().tint(.white)
                    Text("답장 생각 중…").font(.app(12, weight: .medium))
                }.foregroundStyle(.white.opacity(0.8))
            } else if !replySuggestions.isEmpty {
                Button { withAnimation(.easeOut(duration: 0.2)) { repliesExpanded.toggle() } } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles").foregroundStyle(Color(red: 1, green: 0.82, blue: 0.71))
                        Text("추천 답장")
                        Text("\(min(replySuggestions.count, 3))")
                            .font(.app(10, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                        Image(systemName: repliesExpanded ? "chevron.down" : "chevron.up").font(.system(size: 9, weight: .bold))
                    }
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13).frame(height: 36)
                        .background(.black.opacity(0.65), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.2), lineWidth: 1) }
                }.buttonStyle(.plain)
            } else if let replyTurnID {
                Button("다시 추천받기") { beginReplySuggestions(turnID: replyTurnID) }
                    .font(.app(13, weight: .semibold)).foregroundStyle(.white)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .overlay(alignment: .bottom) {
            if repliesExpanded, !replySuggestions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(LocaleStore.text("이렇게 답해볼까요?")).font(.app(15, weight: .bold))
                        Spacer()
                        Button { repliesExpanded = false } label: {
                            Image(systemName: "xmark").frame(width: 36, height: 36)
                        }.accessibilityLabel("추천 답장 닫기")
                    }
                    ForEach(Array(replySuggestions.prefix(3).enumerated()), id: \.element.id) { index, suggestion in
                        Button {
                            input = suggestion.text
                            repliesExpanded = false
                            inputFocused = true
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text("0\(index + 1)").font(.app(11, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.4)).padding(.top, 2)
                                Text(suggestion.text).font(.app(14, weight: .medium))
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(12)
                            .frame(minHeight: 54)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.07), lineWidth: 1) }
                        }
                        .accessibilityLabel(suggestion.text)
                    }
                    Text(LocaleStore.text("선택하면 입력창에 담겨요 · 수정 후 전송"))
                        .font(.app(11)).foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain).foregroundStyle(.white)
                .padding(14)
                .background(Color(white: 0.08).opacity(0.96), in: RoundedRectangle(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.15), lineWidth: 1) }
                .padding(.horizontal, 16)
                .offset(y: -46)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .zIndex(3)
    }

    /// **말하는 도중에도 보낼 수 있다.**
    ///
    /// 예전에는 반응·발화·연출이 끝날 때까지 막았다. 그런데 한 턴이 6~10초라 그동안
    /// 입력이 잠기고, 하고 싶은 말이 생겨도 기다려야 했다 — 통화인데 상대 말이 끝나기를
    /// 기다렸다 말하는 셈이다. 실제 통화에서는 끼어든다.
    ///
    /// 끼어들면 `stopSpeech()` 가 하던 말을 끊는다(소리·자막·말하기 영상). 그래서
    /// 겹쳐 들리지 않는다.
    ///
    /// 막는 것은 **보낼 수 없는 상태**뿐이다. 통화 행이 아직 없거나(callID),
    /// 판을 접는 중이거나, 고백해서 결과를 기다리거나, 턴을 다 썼을 때다.
    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && callID != nil
            && !finishing
            && !didConfess
            && !turnsExhausted
            && creditBlock == nil
    }

    /// 10턴을 다 썼는가. 다 썼으면 더 보내지 못하고 고백만 남는다.
    ///
    /// 여자친구는 예외다 — 미션이 아니라 그냥 통화라서 턴 개념이 없다.
    /// 여기서 잠그면 고백 버튼도 없는 화면이라 갈 곳이 없는 막다른 길이 된다.
    private var turnsExhausted: Bool {
        !RelationshipStage.isGirlfriend(character.id) && (usedTurns >= Self.maxTurns || runClosed)
    }

    /// 행동 영상도 버튼을 누르는 즉시 떠야 하므로 미리 받아 둔다.
    private func prefetchActionVideos() {
        prefetch(actions.compactMap(\.videoURL))
    }

    private func loadActions() async {
        guard actions.isEmpty, let cid = Int(character.id) else { return }
        do {
            let list = try await CallActionAPI.fetchList(characterID: cid, stage: activeStage?.index)
            actions = list.actions
            actionsGirlfriendLocked = list.isGirlfriendLocked
            prefetchActionVideos()
        } catch {
            // 행동 없거나 실패 시 버튼 줄 숨김(빈 목록 유지)
        }
    }

    // 행동 버튼 탭 → 채팅/TTS 없이 행동 영상만 재생 후 idle 복귀.
    // pendingResponses에 등록하지 않으므로 재생 시작 콜백이 메시지·음성을 만들지 않는다.
    private func triggerAction(_ action: CallAction) {
        guard let url = action.videoURL else { return }
        Track.callAction(characterID: character.id, label: action.label)
        AppTrace.send("지정 행동 \(action.label)")
        followupRange = nil
        followupMood = nil
        followupRate = effectiveClipRate
        followupStartedAt = Date()

        // 선택된 프레임에 플레이어를 바로 시작한다. 캐시에 없으면 원격으로 스트리밍하고,
        // 첫 프레임 전까지는 아래의 idle 영상이 그대로 남는다. 가운데 로딩 표시는 띄우지 않는다(대표 지시 2026-10-21).
        startFollowup(CallMediaCache.shared.playbackURL(for: url))
    }

    /// 소리가 끝나는 순간을 잡는다. 그때 준비된 감정 클립을 튼다.
    private func startLipTracking() {
        lipTicker?.cancel()
        lipTicker = Task { @MainActor in
            var was = false
            var ticks = 0
            var silentSince: Date?
            while !Task.isCancelled {
                let now = SpeechActivity.shared.isSpeaking

                // **침묵이 이어질 때만 "말이 끝났다"로 본다.**
                //
                // 음성을 문장 단위로 보내면서 문장 사이에 100ms 안팎의 틈이 생긴다
                // (실측: 입 OFF 44.109 → 입 ON 44.209). 그 순간의 false 로 영상을
                // 끊었더니 클립이 뜬 지 0.4초 만에 죽었다. 발송 완료 여부로는 못
                // 막는다 — `/speak` POST 는 브릿지가 접수하면 바로 끝나고 소리는
                // 그 뒤에 나기 때문이다.
                if now {
                    silentSince = nil
                } else if silentSince == nil {
                    silentSince = Date()
                }
                let settledSilence = (silentSince.map { Date().timeIntervalSince($0) } ?? 0)
                    >= Self.speechGapTolerance

                if now, followupKind == "speaking", playingFollowup == nil,
                   let armed = followupURL {
                    // 틈 사이에 끊겼다가 다시 말하기 시작했다. 영상도 되살린다.
                    startFollowup(armed)
                }

                if now != was {
                    if now, let sentAt = turnSentAt {
                        AppTrace.send(String(
                            format: "⏱ TTS 첫 소리 %.2f초 (전송 후)",
                            Date().timeIntervalSince(sentAt)
                        ))
                        turnSentAt = nil
                    }
                    AppTrace.send("입 \(now ? "ON" : "OFF")")
                    // 말이 끝났다. 준비된 행동 클립이 있으면 링이 첫 프레임으로
                    // 돌아오는 순간에 갈아 끼운다.
                    if !now {
                        // TTS 가 멎었다. 말하기 영상이 돌고 있으면 여기서 끊는다 —
                        // 소리 없이 입만 움직이는 15초를 끝까지 틀 이유가 없다.
                        //
                        // **단, 이 턴의 문장을 다 보낸 뒤에만.** 음성을 문장 단위로
                        // 보내면서 문장 사이에 소리가 잠깐 멎는다. 브릿지가 알려주는
                        // `remaining` 은 보낸 문장까지만 아는 값이라, 첫 문장이 끝나는
                        // 순간 "다 말했다"로 읽혀 영상이 일찍 죽었다.
                        if settledSilence, speechDispatchDone,
                           followupKind == "speaking", playingFollowup != nil {
                            AppTrace.send("말하기 영상 끊음 (TTS 종료)")
                            playingFollowup = nil
                            followupKind = nil
                            if let m = followupMood, m != mood {
                                mood = m
                                prefetch(callClips?.idleURLs(mood: m) ?? [])
                            }
                            followupMood = nil
                        }
                        // 감정 클립은 더 이상 여기서 기다리지 않는다 — 첫 프레임이
                        // 준비되는 즉시 재생한다(onFirstFrame). 늦게 준비된 것만
                        // 혹시 남아 있으면 여기서 마저 튼다.
                        if settledSilence, speechDispatchDone, let url = followupURL {
                            startFollowup(url)
                        }
                    }
                    was = now
                }

                // 전이 순간에만 보면 "OFF 로 바뀐 뒤 계속 조용한" 상태를 못 잡는다.
                // 매 틱 다시 확인한다.
                if !now, settledSilence, speechDispatchDone,
                   followupKind == "speaking", playingFollowup != nil {
                    AppTrace.send("말하기 영상 끊음 (침묵 지속)")
                    playingFollowup = nil
                    followupKind = nil
                    if let m = followupMood, m != mood {
                        mood = m
                        prefetch(callClips?.idleURLs(mood: m) ?? [])
                    }
                    followupMood = nil
                }

                ticks += 1
                // 다리에 남은 발화 시간을 물어본다. 합성이 끝나야 값이 생기므로
                // 계속 물어야 한다. 로컬 컨테이너라 200ms 마다도 부담이 없다.
                if ticks % 4 == 0 { await pollRemaining() }
                if ticks % 20 == 0 {
                    let d = SpeechActivity.shared.drain()
                    AppTrace.send("오디오 렌더=\(d.renders) 최대RMS=\(d.peak) 말하는중=\(now)")
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    /// 게이트웨이가 아는 "지금 말하고 있는가"를 받아 온다.
    ///
    /// 예전에는 다리가 PCM 을 중계하면서 남은 초를 세어 줬다. 그 다리를 걷어내면서
    /// 초를 세는 사람이 없어졌다 — 게이트웨이는 **말하는 중인지와 대기열 길이**만
    /// 안다. 말하기 영상을 언제 끊을지는 그것으로 충분하다. 다만 "0.3초 남았으니
    /// 슬슬 마무리" 같은 미세 조정은 이제 못 한다.
    private func pollRemaining() async {
        guard voice.isConnected, let sid = voice.sessionID else { return }
        var req = URLRequest(url: AppConfig.gatewayBaseURL.appending(path: "/api/sessions"))
        req.timeoutInterval = 2
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sessions = json["sessions"] as? [[String: Any]],
              let mine = sessions.first(where: { $0["session_id"] as? String == sid })
        else { return }
        let busy = (mine["busy"] as? Bool ?? false)
            || ((mine["queue_len"] as? Int ?? 0) > 0)
        // 초를 모르니 "아직 남았다"는 뜻으로 한 박자만 준다. 끝나면 0 이 되고,
        // 그때 화면이 말하기를 접는다.
        SpeechActivity.shared.noteRemaining(busy ? 0.4 : 0)
    }

    /// 기다리는 동안 곰곰히 생각하는 클립을 튼다.
    ///
    /// 답이 오면 `startFollowup` 이 이걸 끊고 감정 클립으로 갈아탄다 — 오버레이가
    /// 하나라 교체만 하면 된다. 무드는 옮기지 않는다: 생각하는 건 중립이라
    /// 이것 때문에 idle 분위기가 바뀌면 안 된다.
    private func startFollowup(_ url: URL, thinking: Bool = false) {
        // 이미 같은 영상이 돌고 있으면 그대로 둔다.
        //
        // 기다리는 동안 곰곰히를 틀었는데 고른 것도 곰곰히인 경우가 있다. 그때
        // 다시 틀면 같은 장면이 처음부터 되감겨 눈에 띄게 튄다. 이어서 보여 주는
        // 편이 자연스럽다 — 어차피 같은 몸짓이다.
        if playingFollowup == url {
            followupURL = nil
            thinkingActive = thinking
            return
        }
        releaseOverlayBandwidth()
        if !url.isFileURL {
            CallMediaCache.shared.pauseDraining()
            overlayOwnsBandwidth = true
        }
        // 재생 중이어도 끊고 새 것을 튼다. 지난 턴이 화면을 붙잡고 있으면 안 된다.
        followupStartedAt = Date()
        playingFollowup = url
        followupURL = nil
        thinkingActive = thinking
    }

    private func releaseOverlayBandwidth() {
        guard overlayOwnsBandwidth else { return }
        overlayOwnsBandwidth = false
        CallMediaCache.shared.resumeDraining()
    }

    /// 갈아입을 수 있는 단계와 미리보기를 받아 둔다.
    ///
    /// 1·2·3 이 늘 있다고 가정하면 안 된다 — 세트가 하나뿐인 캐릭터도 있고,
    /// 클립이 몇 편뿐이라 통화가 성립하지 않는 단계도 있다. 서버가 걸러 준 목록만 쓴다.
    private func loadWardrobe() async {
        do {
            guard let cid = Int(character.id) else { throw URLError(.badURL) }
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            let catalog = try CallStageCatalog(validating: detail)
            wardrobe = detail.stages
            wardrobeCatalog = catalog
        } catch {
            wardrobe = []
            wardrobeCatalog = nil
            AppTrace.record(error, context: "통화 옷장 카탈로그 cid=\(character.id)")
        }
    }

    /// 통화 중에 세트를 갈아입는다.
    ///
    /// 세트가 통째로 바뀌므로 대기 영상부터 다시 받아야 한다. 그 사이 몇 초는
    /// 스트리밍으로 도느라 버벅이는데, 그걸 그대로 보여 주면 고장으로 읽힌다.
    /// 짧게 덮어 두고 새 대기 영상이 손에 들어오면 걷는다.
    private func changeStage(to index: Int) {
        guard index != activeStage?.index,
              let cid = Int(character.id),
              let option = wardrobe.first(where: { $0.index == index }),
              option.unlocked,
              let next = wardrobeCatalog?.stage(index: index)
        else { return }

        AppTrace.send("갈아입기 \(activeStage?.index ?? 0) → \(index)")
        changing = true
        liveStage = next
        // 첫 프레임 전에 갈아입었다면 포스터도 새 단계 것으로 바꾼다. 이미 영상이
        // 떠서 포스터를 내렸으면 플레이어가 무시한다.
        posterURL = option.photo
        // 이전 단계 세트를 계속 받고 있으면 그건 이제 쓸 데가 없다.
        CallMediaCache.shared.stopDraining()

        Task {
            defer { changing = false }
            guard let clips = try? await CallClipsAPI.fetch(characterID: cid, stage: index) else {
                return
            }

            // **파일이 손에 들어온 뒤에 갈아 끼운다.**
            //
            // 예전에는 세트를 먼저 물리고 받기 시작했다. 그러면 플레이어가 캐시에 없는
            // 원격 주소를 잡아 스트리밍으로 돌기 시작하는데, 그게 몇 초씩 버벅여
            // "느리다"로 보였다. 받아 놓고 바꾸면 로컬 파일이라 즉시 뜬다.
            //
            // 통화 시작 3초 뒤 옷장 대기 영상을 미리 받아 두므로 대개 이미 캐시에 있고,
            // 그때는 여기서 기다리는 시간이 0 이다.
            let idles = clips.idleURLs(mood: "good")
            if let first = idles.first {
                let began = Date()
                await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                    // 못 받으면 3초에 포기하고 스트리밍으로라도 넘어간다 — 영영 안 바뀌는 것보다 낫다.
                    CallMediaCache.shared.localURL(for: first, timeout: 3) { _ in done.resume() }
                }
                AppTrace.send(String(format: "⏱ 갈아입기 대기영상 %.2f초", Date().timeIntervalSince(began)))
            }

            callClips = clips
            mood = "good"
            cacheGeneration += 1

            // 갈아입은 단계의 나머지는 **뒤에서 한 줄로** 받는다. 여러 갈래로 동시에
            // 걸면 지금 화면에 뜰 클립과 회선을 다퉈 재생이 멈춘다.
            let rest = (clips.speakingURLs + Array(idles.dropFirst())
                + clips.backgroundURLs(mood: mood))
                .filter { !CallMediaCache.shared.isCached($0) }
            CallMediaCache.shared.startDraining(rest)
            let list = try? await CallActionAPI.fetchList(characterID: cid, stage: index)
            actions = list?.actions ?? []
            actionsGirlfriendLocked = list?.isGirlfriendLocked ?? false
            prefetchActionVideos()
        }
    }

    /// 다른 열린 단계의 대기 영상 한 편씩. 통화가 붙기 전에 같이 받는다.
    ///
    /// 갈아입기는 **대기 영상이 손에 있어야** 화면이 그 단계가 된다. 진입 묶음에
    /// 넣어 두면 사용자가 언제 눌러도 즉시 바뀐다. 세트 전체(단계당 360MB)가
    /// 아니라 한 편씩이라 비용이 작다.
    /// 다른 열린 단계에서 받을 것 — 단계마다 대기 영상 한 편(갈아입기용)을 먼저, 그다음 세트 전부.
    private func otherStageDownloads(characterID cid: Int, except current: Int) async -> [URL] {
        // 옷장 목록이 아직 없으면(진입 직후) 프로필에서 바로 읽는다.
        let options: [CallStageOption]
        if !wardrobe.isEmpty {
            options = wardrobe
        } else if let detail = try? await CharacterProfileAPI.fetch(characterID: cid) {
            options = detail.stages
        } else {
            return []
        }
        let others = options.filter { $0.unlocked && $0.index != current }
        guard !others.isEmpty else { return [] }

        var sets: [(index: Int, clips: CallClips)] = []
        await withTaskGroup(of: (Int, CallClips?).self) { group in
            for option in others {
                group.addTask { (option.index, try? await CallClipsAPI.fetch(characterID: cid, stage: option.index)) }
            }
            for await (index, clips) in group {
                if let clips { sets.append((index, clips)) }
            }
        }
        sets.sort { $0.index < $1.index }
        let firstIdles = sets.compactMap { $0.clips.idleURLs(mood: "good").first }
        let rest = sets.flatMap { $0.clips.idleURLs(mood: "good") + $0.clips.speakingURLs + $0.clips.backgroundURLs(mood: "good") }
        var seen = Set<URL>()
        return (firstIdles + rest).filter { seen.insert($0).inserted }
    }

    /// 다른 단계의 대기 영상을 한 편씩 미리 받아 둔다.
    ///
    /// 갈아입기는 **대기 영상이 손에 있어야** 화면이 그 단계가 된다. 세트를 통째로
    /// 받으면 단계당 360MB 라 회선을 다 먹지만, 대기 한 편(약 7MB)이면 즉시 바뀌고
    /// 나머지는 갈아입은 뒤에 받아도 늦지 않다.
    ///
    /// 지금 단계와 잠긴 단계는 건너뛴다.
    private func prefetchWardrobeIdles() async {
        guard let cid = Int(character.id) else { return }
        let others = wardrobe.filter { $0.unlocked && $0.index != activeStage?.index }
        guard !others.isEmpty else { return }
        // 단계마다 조회를 순서대로 기다리면 그만큼 늦다. 한꺼번에 던진다.
        var first: [URL] = []
        await withTaskGroup(of: URL?.self) { group in
            for option in others {
                group.addTask {
                    let clips = try? await CallClipsAPI.fetch(characterID: cid, stage: option.index)
                    return clips?.idleURLs(mood: "good").first
                }
            }
            for await url in group {
                if let url { first.append(url) }
            }
        }
        guard !first.isEmpty else { return }
        AppTrace.send("옷장 대기영상 미리받기 \(first.count)편")
        CallMediaCache.shared.prefetch(first)
    }

    /// 첫 프레임 전에 깔 그림. **지금 단계의 사진만** 쓴다.
    ///
    /// 예전에는 프로필 사진을 깔았는데, 그건 단계와 무관한 한 장이라 2·3단계 통화를
    /// 시작하면 1단계 의상이 먼저 번쩍이고 대기 영상으로 바뀌었다. 단계를 모르거나
    /// 그 단계 사진이 없으면 검은 화면으로 둔다(`posterURL == nil`).
    private func loadPoster() async {
        guard posterURL == nil, let cid = Int(character.id),
              let stageIndex = activeStage?.index else { return }
        let detail = try? await CharacterProfileAPI.fetch(characterID: cid)
        // 받는 사이 옷을 갈아입었으면 이 사진은 이미 다른 단계다.
        guard activeStage?.index == stageIndex else { return }
        posterURL = detail?.stagePhotoURL(stage: stageIndex)
    }

    /// 앞 화면에서 고른 단계의 세트로 통화한다. 고르지 않고 들어왔으면 서버 기본값(1단계).
    private func loadCallClips() async {
        guard callClips == nil, let cid = Int(character.id) else {
            AppTrace.send("클립 로드 건너뜀 (이미 있음)")
            return
        }
        do {
            let clips = try await CallClipsAPI.fetch(characterID: cid, stage: activeStage?.index)
            callClips = clips

            // 립싱크 세트가 있으면 그쪽을 쓴다. 세그먼트가 0.5초라 통짜 클립처럼
            // 통째로 받을 필요가 없다 — 재생하면서 필요한 조각만 가져온다.
            // idle 매니페스트가 여러 벌이면 다 넘긴다. 한 벌만 쓰면 12초짜리 같은
            // 동작이 통화 내내 반복돼 티가 난다.
            AppTrace.send("클립 mood=\(mood) idle=\(clips.idleURLs(mood: mood).count)")

            // ① 통화가 붙기까지 받는 것 — **모든 단계의 대기 영상** + 말하기 + 곰곰히.
            //
            // 여자친구는 통화 중에 옷을 갈아입는다. 그때 바로 바뀌려면 그 단계의 대기
            // 영상이 이미 손에 있어야 한다 — 눌러 놓고 받기 시작하면 몇 초를 기다린다.
            // 단계당 한 편(약 7MB)이라 셋을 다 받아도 20MB 남짓이다.
            // 연결 화면이 이미 인사·대기·말하기·행동을 받아 두었다. 여기서 같은 것을
            // 또 걸면 **회선을 나눠 쓰느라 지금 화면에 뜰 클립이 멈춘다** — 실측으로
            // 진입 직후 재생이 굳었다. 남은 것만 뒤에서 한 줄로 받는다.
            startLipTracking()
            // 여기까지가 '지금 당장 필요한 것'이다. 통화가 붙었으니 나머지는 뒤에서
            // 한 편씩 계속 받는다 — 인사부터, 그다음은 재생될 법한 순서대로.
            //
            // 턴이 올 때마다 8MB 를 그 자리에서 받는 게 지금의 기다림이다. 미리 받아
            // 두면 서버가 고른 클립이 이미 손에 있을 확률이 올라간다. 회선을 다투지
            // 않도록 한 번에 한 편만 받는다.
            // ② 붙은 뒤 뒤에서 받는 것. 다 받는 데 얼마나 걸리는지가 이 통화의 여유다.
            var background = clips.backgroundURLs(mood: mood)
            if RelationshipStage.isGirlfriend(character.id) {
                // 여자친구는 통화 중에 단계(옷)를 갈아입으므로 **열린 모든 단계**를 받는다.
                // 갈아입기용 대기 영상 한 편씩이 먼저, 그다음 각 단계 세트 전부. **배경 줄에
                // 넣는다** — 급하지 않고, 급한 통로에 넣으면 지금 트는 클립과 회선을 다툰다.
                // 여자친구가 아니면 지금 단계 세트만 받는다(위 background).
                background += await otherStageDownloads(characterID: cid, except: clips.stage)
            }
            // 이미 손에 있는 것은 줄에서 뺀다.
            background = background.filter { !CallMediaCache.shared.isCached($0) }
            AppTrace.send("배경 다운로드 시작 \(background.count)편")
            // 연결 화면이 마감 안에 못 받고 넘긴 것(고른 단계의 인사·대기·말하기·행동) **뒤에**
            // 붙인다. startDraining 으로 갈아 끼우면 그것들이 버려지고, 따로 받으면 회선을 나눠 쓴다.
            CallMediaCache.shared.appendDraining(background) { seconds, bytes, total in
                AppTrace.send(String(
                    format: "⏱ 배경 다운로드 완료 %.0f초 %d편 %.0fMB (평균 %.1fMB/s)",
                    seconds, total, Double(bytes) / 1_000_000,
                    seconds > 0 ? Double(bytes) / 1_000_000 / seconds : 0
                ))
            }
        } catch {
            // 실패 시 번들 placeholder 루프 유지
        }
    }

    /// 통화에 쓸 영상을 미리 로컬로 받아 둔다. 다 받히면 다음 전환부터 로컬 파일로 재생된다.
    private func prefetch(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        CallMediaCache.shared.prefetch(urls) { cacheGeneration += 1 }
    }

    /// 첫 인사는 서버에 보내지 않는다.
    ///
    /// 예전에는 들어가자마자 "안녕"을 유저 발화로 보냈다. 문제가 셋이었다.
    ///
    /// - 그동안 `isSending` 이 켜져 **입력이 막힌다.** 대화를 chat-svc 로 넘기면서
    ///   한 턴이 7~12초가 되어, 통화에 들어가면 10초 넘게 아무것도 못 친다.
    /// - 10턴 제한에서 **한 턴을 그냥 쓴다.** 유저가 아무 말도 안 했는데.
    /// - 유저가 쓰지도 않은 말이 기록에 남는다.
    ///
    /// 대신 **캐릭터가 먼저 말을 건다.** 유저 발화 없이 만들어지는 turn 0 이라
    /// 턴 예산을 쓰지 않고 기록에도 유저 말이 남지 않는다.
    ///
    /// 음성 회선이 붙은 뒤에 부른다 — `ttsClientID` 가 있어야 첫 마디도 소리로 나간다.
    /// 서버가 이 기능을 꺼 뒀거나(404) 이미 대화가 시작된 run 이면(409) 조용히 넘어가고
    /// 예전처럼 빈 화면으로 시작한다. 대기 영상이 돌고 있어 비어 보이지 않는다.
    private func loadGreetingIfNeeded(generation: Int) async {
        guard openingGeneration.accepts(generation), messages.isEmpty,
              !isSending, !openingStarted else { return }
        // 화면의 다른 상태 변화나 SwiftUI task 재실행이 이 아래의 네트워크 요청과
        // 겹치지 않도록, 첫 대기 전에 먼저 잠근다.
        openingStarted = true
        // 통화 생성 task와 인사 task는 별도로 시작될 수 있다. 통화 id가 생길 때까지
        // 잠깐 기다린 뒤에만 opening 스트림을 연다.
        for _ in 0..<20 where callID == nil {
            guard openingGeneration.accepts(generation), messages.isEmpty, !isSending else { return }
            do {
                try await Task.sleep(nanoseconds: 100_000_000)
            } catch {
                return
            }
        }
        guard callID != nil, !resumingCall else { return }
        // 회선이 붙기를 잠깐 기다린다. 못 붙어도 글자는 받는다 — 소리만 없다.
        for _ in 0..<20 where !voice.isConnected {
            guard openingGeneration.accepts(generation), callID != nil,
                  messages.isEmpty, !isSending else { return }
            do {
                try await Task.sleep(nanoseconds: 100_000_000)
            } catch {
                return
            }
        }
        // 기다리는 동안 사용자가 먼저 전송했을 수 있다. 이 검사가 없으면 오프닝이
        // 새 사용자 턴의 자막·히스토리를 뒤늦게 초기화한다.
        guard openingGeneration.accepts(generation), callID != nil,
              messages.isEmpty, !isSending else { return }
        // 첫 마디는 다른 턴과 같은 스트림으로 온다. 저작된 첫 마디는 `output_ready` 한 프레임에
        // 소리 주소(`audioUrl`)까지 실려 오고 `.commit` 이 그 파일을 튼다 — 미리 받아 둘 것이
        // 없다. 생성 첫 마디는 일반 턴처럼 회선으로 소리가 온다.
        do {
            try await streamOpening(generation: generation)
        } catch let error where InsufficientCreditError.matches(error) {
            enterCreditExhausted()
        } catch {
            // 첫 마디는 없어도 통화는 된다. 화면에 오류를 띄우지 않는다.
        }
    }

    // 서버가 첫 소리를 안 내면 앱이 직접 읽어 주던 안전장치가 여기 있었다.
    // chat-svc 가 문장이 닫힐 때마다 스스로 보내는 지금은 같은 말이 두 번 난다.

    /// 오프닝 SSE 를 일반 턴과 **완전히 같은 경로로** 받는다.
    ///
    /// 재접속·초안 검증·자막 흐름이 전부 `streamTurn` 과 같은 코드를 타므로, 첫 마디만
    /// 다르게 동작할 여지가 없다. 다른 것은 요청 몸통뿐이다.
    private func streamOpening(generation: Int) async throws {
        guard openingGeneration.accepts(generation), messages.isEmpty, !isSending else {
            throw CancellationError()
        }
        streamedThisTurn = false
        speechDispatchDone = false
        provisionalSubtitle = nil
        activePacer?.reset()
        activePacer = nil
        removeMessages(ids: subtitleTurn.cancel())
        beginSubtitleTurn()
        subtitlePresenting = false
        let sentAt = Date()
        // 회선이 붙어 있으면 `ttsClientId` 를 싣는다. 저작된 첫 마디는 서버가 회선으로 소리를
        // 보내지 않으므로(파일 주소가 `output_ready` 에 실린다) 같은 말이 두 번 나지 않는다.
        // 생성 첫 마디는 일반 턴처럼 이 채널로 소리가 온다.
        let request = ConversationTurnRequest.opening(
            characterRef: character.id,
            ttsClientID: voice.isConnected ? voice.clientID : nil
        )
        let turnID = try await ConversationTurnStream(transport: ConversationStreamAPI.live).run(request: request) { effect in
            guard openingGeneration.accepts(generation) else { return }
            applyCallTurnEffect(effect, sentAt: sentAt)
        }
        guard openingGeneration.accepts(generation) else { throw CancellationError() }
        if !streamedThisTurn {
            throw ConversationStreamAPI.StreamError.server(status: 200, code: "EMPTY_STREAM")
        }
        beginReplySuggestions(turnID: turnID)
    }

    /// 결과 보기 — 이 판을 닫고 판정을 받는다.
    ///
    /// 예전에는 고백 문장을 앱이 지어내 평범한 채팅으로 보냈다. 그런데 chat-svc 는
    /// **자유 텍스트로는 챕터를 끝내지 않는다** — 그 문장은 턴만 하나 쓰고 판정에
    /// 아무 영향이 없었다. 지금은 종료 API 가 저쪽 `finalize` 를 불러 성패를 받고,
    /// 캐릭터의 마지막 대사(수락·거절)도 거기서 온다.
    private func confess() {
        guard canConfess else { return }
        Track.confess(characterID: character.id, turn: usedTurns)
        didConfess = true
        finishConversation()
    }

    private func sendMessage() {
        // 게스트는 여기까지다. 입력창을 미리 잠그지 않고 **보내는 순간** 막는다 —
        // 잠가 두면 무엇 때문에 못 쓰게 됐는지 모른 채 화면만 굳는다. 쓴 말을 보내려던
        // 참에 이유를 만나야 로그인이 그 자리에서 할 일이 된다.
        if guestTurnsSpent {
            guestBlock = .turns(GuestCallGate.limit)
            AppTrace.send("게스트 대화 한도 도달 \(GuestCallGate.limit)마디")
            return
        }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // `isSending` 은 **접수 왕복**이 겹치는 것만 막는다(같은 글이 두 번 가는 것).
        // 캐릭터가 말하는 중인지는 보지 않는다 — 그건 끼어들 수 있어야 한다.
        guard !trimmed.isEmpty, !isSending, creditBlock == nil else { return }
        hideReplySuggestions()

        // 아직 말하는 중에 끼어들었다. 하던 말을 끊는다 — 새 질문을 던졌는데 지난
        // 답이 계속 흐르면 대화가 겹친다.
        stopSpeech()
        invalidateOpening()
        beginSubtitleTurn()
        let sentMessageID = appendMessage(fromMe: true, text: trimmed)
        if authManager.isGuest { GuestCallGate.spend() }
        Track.callMessage(characterID: character.id, turn: usedTurns)
        input = ""
        // 넣지 않고 보낸 받아쓴 글이 다음 턴까지 남으면 헷갈린다.
        dictated = ""
        // 다 쳤으면 키보드는 내려간다. 통화 화면은 얼굴이 주인공이라
        // 보낸 뒤에도 키보드가 화면 절반을 차지하고 있을 이유가 없다.
        inputFocused = false

        sendTask = Task {
            isSending = true
            defer { isSending = false }

            do {
                try await send(message: trimmed)
            } catch is CancellationError {
                return
            } catch let error where InsufficientCreditError.matches(error) {
                // 서버가 턴을 받지 않았다. 보낸 말은 입력창으로 돌려 둔다 — 충전한 뒤
                // 그대로 다시 보내면 된다.
                removeMessages(ids: [sentMessageID])
                if input.isEmpty { input = trimmed }
                enterCreditExhausted()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func send(message: String) async throws {
        guard let cid = Int(character.id) else { return }
        // 고른 단계를 함께 보낸다. 안 보내면 서버가 1단계 세트에서 반응·발화를 고르는데,
        // 대기 영상은 이 단계 것이라 클립이 넘어갈 때 의상이 바뀐다.
        let sentAt = Date()
        lastUserMessage = message
        // 곰곰히 생각하는 영상은 더 이상 틀지 않는다.
        //
        // 답이 3초 남짓 걸리던 시절의 가림막이었다. 지금은 스트리밍이라 첫 문장이
        // 1.8초쯤 도착하고 자막이 바로 흐르기 시작한다 — 그 위에 생각하는 영상을
        // 덮으면 이미 말하고 있는데 아직 고민하는 모습이 된다.

        // 스트리밍을 먼저 시도한다. 위임 캐릭터는 서버가 재생 계획을 만들지 않으므로
        // (`_SkipPlayback`) 스트림으로 바꿔도 클립 쪽에서 잃는 것이 없다.
        do {
            try await streamTurn(message: message, sentAt: sentAt)
            return
        } catch let error as ConversationStreamAPI.StreamError where error.shouldFallBack {
            // 위임 대상이 아니거나 서버가 스트림을 껐다. 예전 경로로 내려간다.
        } catch let error as ConversationStreamAPI.StreamError where error.isInsufficientCredit {
            // 크레딧이 모자라 턴을 받지 않았다. 예전 경로로 내려가도 같은 402 다.
            throw error
        } catch {
            if streamedThisTurn {
                // 대사를 이미 받아 화면과 음성에 썼다. 다시 보내면 같은 말을 두 번
                // 한다 — 서버에도 이미 저장돼 있다.
                throw error
            }
        }

        let response = try await ConversationAPI.send(
            characterID: cid,
            message: message,
            stage: activeStage?.index,
            // 음성 회선이 열려 있으면 서버가 mp3 를 안 만든다 — 4초가 빠진다.
            ttsClientID: voice.isConnected ? voice.clientID : nil
        )
        AppTrace.send(String(format: "⏱ 채팅 왕복 %.2f초", Date().timeIntervalSince(sentAt)))
        // 소리는 회선으로 따로 흘러온다. 글자가 도착한 시각과 첫 소리가 난 시각은
        // 다르고, 사용자가 "느리다"고 느끼는 건 뒤엣것이다.
        turnSentAt = sentAt
        applyPlayback(response)
    }

    private func streamTurn(message: String, sentAt: Date) async throws {
        streamedThisTurn = false
        speechDispatchDone = false
        provisionalSubtitle = nil
        activePacer?.reset()
        activePacer = nil
        removeMessages(ids: subtitleTurn.cancel())
        subtitlePresenting = false
        // 지난 턴 이후 카메라가 폰 안에서 본 것(공개 열쇠만). 카메라가 꺼져 있으면 nil 이라 몸통이 지금과 같다.
        // 요청 값에 묶여 있어서 스트림 재시도·복구는 같은 관찰을 그대로 다시 보낸다.
        var request = ConversationTurnRequest(
            characterRef: character.id,
            message: message,
            clientMessageID: UUID().uuidString,
            ttsClientID: voice.isConnected ? voice.clientID : nil,
            observation: camera.observationForTurn()
        )
        request.asides = pendingAsides
        pendingAsides = []
        let turnID = try await ConversationTurnStream(
            transport: ConversationStreamAPI.live,
            awaitAssessment: !RelationshipStage.isGirlfriend(character.id)
        ).run(request: request) { effect in
            applyCallTurnEffect(effect, sentAt: sentAt)
        }
        if !streamedThisTurn {
            throw ConversationStreamAPI.StreamError.server(status: 200, code: "EMPTY_STREAM")
        }
        beginReplySuggestions(turnID: turnID)
    }

    private func hideReplySuggestions() {
        replySuggestionGeneration += 1
        replySuggestionTask?.cancel()
        replySuggestionTask = nil
        replySuggestions = []
        repliesExpanded = false
        repliesLoading = false
        replyTurnID = nil
    }

    private func beginReplySuggestions(turnID: String?) {
        hideReplySuggestions()
        guard let turnID, !turnID.isEmpty else { return }
        replyTurnID = turnID
        repliesLoading = true
        let generation = replySuggestionGeneration
        replySuggestionTask = Task { @MainActor in
            let items = await ReplySuggestionsAPI.load(characterRef: character.id, turnID: turnID)
            guard !Task.isCancelled, generation == replySuggestionGeneration else { return }
            repliesLoading = false
            replySuggestions = items
            replySuggestionTask = nil
        }
    }

    private func applyCallTurnEffect(_ effect: ConversationTurnEffect, sentAt: Date) {
        // 크레딧이 떨어졌으면 받던 답을 더 쓰지 않는다 — 자막도, 소리를 다시 켜는 것도.
        guard creditBlock == nil else { return }
        switch effect {
        case .accepted:
            // 끼어들며 껐던 소리를 되살린다. 새 음성은 이 뒤에 오므로 옛 소리가
            // 새어 나올 일이 없다.
            voice.setMuted(false)
            break
        case .appendDraft(let delta, _):
            if !streamedThisTurn {
                streamedThisTurn = true
                turnSeq += 1
                turnSentAt = sentAt
            }
            subtitlePresenting = true
            if activePacer == nil {
                let mine = turnSeq
                activePacer = StreamTextPacer { [self] word in
                    guard mine == turnSeq else { return }
                    revealSubtitle(word)
                }
            }
            activePacer?.append(delta)
            // 여기서 `complete` 를 자막에 직접 넣으면 안 된다. 완충 큐도 같은 글자를
            // **이어붙이는** 방식으로 흘려보내므로 앞부분이 두 번 그려진다("생생색은").
            // 자막에 쓰는 경로는 큐 하나로만 둔다.
        case .clearDraft:
            activePacer?.reset()
            activePacer = nil
            removeMessages(ids: subtitleTurn.cancel())
            provisionalSubtitle = nil
            subtitlePresenting = false
        case .commit(let segments, let audioURL):
            let whole = segments
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            // 저작된 첫 마디의 소리. 회선(WebRTC)이 아니라 파일이라 회선이 안 붙어 있어도 들리고,
            // 서버는 이 턴을 회선으로 내지 않으므로 겹치지 않는다. 일반 턴에는 주소가 없다.
            if let audioURL {
                speak(CallMediaCache.shared.playbackURL(for: audioURL))
                // 입모양과 말하기 영상이 이 신호를 본다. 회선 소리가 아니므로 직접 알린다.
                SpeechActivity.shared.expectSoon()
            }
            // 초안이 한 글자도 안 나온 결과도 같은 페이서에 넣는다. 한꺼번에 모든
            // 문장을 붙이면 자막은 `messages.last`만 그려 앞 문장들이 보이지 않는다.
            guard streamedThisTurn, let pacer = activePacer else {
                guard !whole.isEmpty else {
                    subtitleTurn.complete()
                    provisionalSubtitle = nil
                    subtitlePresenting = false
                    // `streamTurn`이 EMPTY_STREAM으로 판단해 기존 API로 폴백한다.
                    return
                }
                if !streamedThisTurn {
                    turnSeq += 1
                    turnSentAt = sentAt
                    streamedThisTurn = true
                }
                let turn = turnSeq
                subtitlePresenting = true
                // 자막을 그리기 **전에** 고르러 보낸다 — 아래 이유는 아래 경로와 같다.
                pickFollowupClip(for: whole)
                Task { @MainActor in
                    guard await presentCanonicalSubtitle(whole, turn: turn) else { return }
                    speechDispatchDone = true
                    finishIfTurnsExhausted()
                }
                return
            }

            // **흐르던 자막을 여기서 끊지 않는다.** 서버는 2.4초에 끝내지만 화면은
            // 9초짜리다. 지금 정본으로 갈아치우면 읽는 도중에 글자가 통째로 튀어
            // "주르르륵" 이 깨진다. 남은 글자를 다 흘려보낸 뒤에 맞춘다.
            pacer.finishInput()
            // **자막을 다 흘리기 전에** 고르러 보낸다.
            //
            // 정본(`whole`)은 지금 이미 손에 있다. 그런데 이 호출이 `drain()` 뒤에
            // 있던 탓에, 자막이 다 그려질 때까지(5.5자/초라 12초쯤) 요청조차 나가지
            // 않았다. 추론 2초가 그 12초 **뒤에** 붙어서, 말이 다 끝나고 한참 있다가
            // 몸짓이 나왔다. 여기서 보내면 그 2초가 말하는 시간 안에 묻힌다.
            pickFollowupClip(for: whole)
            let turn = turnSeq
            Task { @MainActor in
                await pacer.drain()
                // 흐르는 사이에 다음 턴이 시작됐으면 이 결과는 버린다.
                guard turn == turnSeq, pacer === activePacer else { return }
                activePacer = nil
                for sentence in subtitleTurn.finish() {
                    let id = appendMessage(fromMe: false, text: sentence)
                    subtitleTurn.recordDisplayed(id: id, text: sentence)
                }
                provisionalSubtitle = nil

                // 안전 가드나 재시도가 초안을 고쳤다면 서버 정본으로 이번 문장들만 맞춘다.
                let committed = DialogueSentenceBuffer.sentences(in: whole)
                let reconciliation = subtitleTurn.reconciliation(with: committed)
                removeMessages(ids: reconciliation.removeIDs)
                for sentence in reconciliation.appendTexts {
                    appendMessage(fromMe: false, text: sentence)
                }
                subtitleTurn.complete()
                subtitlePresenting = false
                speechDispatchDone = true
                finishIfTurnsExhausted()
            }
        case .affinity(let assessment):
            if let callID { RecentCallAffinity.remember(assessment.affinity, for: callID) }
            withAnimation(.easeOut(duration: 0.35)) {
                affinity = assessment.affinity
                affinityDelta = assessment.affinity.lastTurn?.turnTotal
            }
            affinityDeltaTask?.cancel()
            affinityDeltaTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { affinityDelta = nil }
            }
        }
    }

    private func replaceLastReply(with text: String) {
        guard let last = messages.last, !last.fromMe else {
            appendMessage(fromMe: false, text: text)
            return
        }
        messages[messages.count - 1] = ChatMessage(
            id: last.id, fromMe: false, text: text, kind: .call
        )
    }

    private func dropLastReply() {
        guard let last = messages.last, !last.fromMe else { return }
        removeMessages(ids: [last.id])
    }

    /// 답변을 화면에 붙이고 재생 계획을 큐에 싣는다.
    ///
    /// 말풍선은 영상 재생 여부와 무관하게 **받는 즉시** 붙인다. 예전에는 발화 클립이
    /// 재생을 시작하는 콜백에 묶어 뒀는데, 클립 로딩이 막히면 답변이 영영 안 보였다.
    /// 대화는 영상이 없어도 성립해야 한다.
    private func applyPlayback(_ response: SendMessageResponse) {
        // 새 턴이다. 지난 턴이 남긴 것은 재생 중이든 대기 중이든 다 버린다 —
        // 사용자가 말을 끊고 다음 얘기를 시작했으니 화면도 따라가야 한다.
        turnSeq += 1
        // 기다리는 중이면 그대로 둔다. 행동이 도착하면 그때 갈아탄다.
        if !thinkingActive {
            releaseOverlayBandwidth()
            playingFollowup = nil
            followupStartedAt = nil
        }
        followupURL = nil
        followupRange = nil
        followupMood = nil

        // 한 턴의 답변은 **한 덩어리로** 넣는다.
        //
        // 조각마다 따로 넣으면 자막이 마지막 조각만 보여 준다(자막은 `messages.last`
        // 하나만 그린다). 소리는 조각 전부가 이어서 나오므로, 앞 문단은 들리는데
        // 화면에는 없는 상태가 됐다. 들리는 말과 보이는 말이 어긋나면 안 된다.
        let whole = response.replyTexts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !whole.isEmpty {
            let turn = turnSeq
            subtitlePresenting = true
            Task { @MainActor in
                guard await presentCanonicalSubtitle(whole, turn: turn) else { return }
                finishIfTurnsExhausted()
            }
        }

        // 음성. 회선이 열려 있으면 서버가 이미 보냈다 — 앱은 입 열 준비만 한다.
        // 아니면 예전처럼 mp3 를 튼다. 둘을 같이 틀면 겹쳐 들리므로 하나만 고른다.
        if voice.isConnected {
            // Server-owned voice already dispatched committed text on the live channel.
        } else {
            speak(response.audio)
        }

        // 말하는 동안만 입이 움직인다.
        //
        // 회선이 열려 있으면 **실제로 나가는 소리**를 재서 연다(startLipTracking).
        // 여기서 할 일이 없다. 회선이 없어 mp3 를 트는 경우에만 글자 수 추정치로
        // 대신한다 — AVPlayer 가 트는 소리는 오디오 장치를 안 거쳐서 잴 수가 없다.
        // 말하기 뒤에 붙일 행동 클립을 지금 고르러 보낸다.
        //
        // 답변에 끼워 오지 않고 따로 부르는 이유는 지연이다 — 이 클립은 말이 끝난
        // **뒤에야** 쓰이므로 답변을 붙잡을 이유가 없다. 음성이 흐르는 6~10초 안에
        // 고르기(가벼운 모델)와 내려받기(8MB 남짓)가 다 끝난다.
        pickFollowupClip(for: response.replyTexts.joined(separator: " "))
    }

    /// 말이 끝난 뒤 붙일 행동 클립을 고르러 보낸다.
    ///
    /// 답변에 끼워 오지 않고 따로 부르는 이유는 지연이다 — 이 클립은 말이 끝난
    /// **뒤에야** 쓰이므로 답변을 붙잡을 이유가 없다.
    private func pickFollowupClip(for texts: String) {
        guard !texts.isEmpty else { return }
        if let cid = Int(character.id) {
            // 같은 발화로는 한 번만 고른다.
            guard pickedFor != texts else { return }
            pickedFor = texts
            let mine = turnSeq
            Task { @MainActor in
                let pickAt = Date()
                let picked = await FollowupClipAPI.pick(
                    characterID: cid, replyText: texts,
                    userMessage: lastUserMessage, stage: activeStage?.index
                )
                let pickSeconds = Date().timeIntervalSince(pickAt)

                // 못 골랐어도 남긴다. 조용히 지나가면 "왜 아무 반응이 없지"의 원인을
                // 로그에서 찾을 수 없다 — 추론이 느린 건지, 고를 게 없었던 건지 갈린다.
                guard let pick = picked, let clip = pick.clip, let url = URL(string: clip.url) else {
                    AppTrace.send(String(
                        format: "⏱ 클립 추론 %.2f초 → %@",
                        pickSeconds, picked == nil ? "실패" : "고른 것 없음"
                    ))
                    return
                }
                AppTrace.send(String(
                    format: "⏱ 클립 추론 %.2f초 → \(pick.kind)/\(clip.clipKey)",
                    pickSeconds
                ))
                // 고르는 사이에 다음 턴이 시작됐으면 이 결과는 버린다.
                guard mine == turnSeq else {
                    AppTrace.send("지난 턴 클립 폐기 \(clip.clipKey)")
                    return
                }
                // 선택 즉시 원격 또는 캐시 URL을 플레이어에 넘긴다. fetchNow까지 동시에
                // 돌리면 같은 파일을 AVPlayer와 캐시가 두 번 받아 첫 프레임이 더 늦어진다.
                clipReadyAt = Date()
                let playable = CallMediaCache.shared.playbackURL(for: url)
                followupMood = pick.mood

                if pick.kind == "speaking" {
                    // 감정이 안 잡힌 평범한 말 — 말하는 영상을 TTS 가 나오는 동안만.
                    // 원속도로 틀되, 소리가 멎으면 아래 티커가 곧바로 끊는다.
                    // 서버 배속(call.video_rate)도 여기엔 안 건다 — 입 모양이 소리와 어긋난다.
                    followupRange = nil
                    followupRate = 1.0
                    followupKind = "speaking"
                    startFollowup(playable)
                } else {
                    // 감정 클립은 선택 결과를 받은 즉시 실제 재생 상태로 넘긴다.
                    //
                    // 예전에는 `followupURL` 에만 넣고 opacity 0 인 플레이어가
                    // readyToPlay 를 알리면 그제야 `playingFollowup` 으로 옮겼다. 그런데
                    // SwiftUI 가 완전히 투명한 UIViewRepresentable 을 만들지 않는 경우
                    // AVPlayerItem 자체가 생기지 않아 콜백도 영원히 오지 않았다. 바탕
                    // 영상은 아래에 계속 있으므로 바로 재생을 시작해도 첫 프레임 전까지
                    // 검은 화면은 생기지 않는다.
                    followupRange = nil
                    followupRate = effectiveClipRate
                    followupKind = "emotion"
                    startFollowup(playable)
                }
            }
        }

        // 예전 재생 계획(reaction → speaking → followup)은 쓰지 않는다.
        // 지금은 감정 클립 하나를 골라 오버레이로 튼다 — 위 pickFollowupClip 이 그 일을 한다.
        //
        // 여기 있던 옛 계획 처리 코드는 `return` 뒤라 실행되지 않았고, 스트리밍 경로가
        // 클립 선택을 따로 부르게 되면서 `response` 를 참조할 수도 없어 걷어냈다.
    }

    /// 하던 말을 끊는다. 사용자가 끼어들었을 때 부른다.
    ///
    /// 소리는 WebRTC 로 들어오고, 서버는 이미 보낸 것을 못 멈춘다 — 오디오 브릿지에
    /// 중단 API 가 없다. 그래서 **받는 쪽에서 트랙을 끈다.** 남은 소리는 계속 흘러오지만
    /// 재생되지 않고 버려지고, 다음 턴이 접수되면 다시 켠다.
    private func stopSpeech() {
        speechChain?.cancel()
        speechChain = nil
        speechPlayer?.pause()
        speechPlayer = nil
        AppTrace.send("끼어들기 — 하던 말 끊음")
        voice.setMuted(true)
        // 받는 쪽에서 트랙만 끄면 소리는 계속 흘러온다. 새 턴이 접수되며 다시 켜는
        // 순간(0.2초 뒤) 남은 꼬리가 그대로 이어졌다. 보내는 쪽에서 버려야 끊긴다.
        // 게이트웨이가 재생 중인 발화와 대기열을 버린다(barge-in). 예전에는 다리에
        // 같은 창구를 따로 만들어 뒀는데, 게이트웨이가 원래 갖고 있던 일이다.
        if let sid = voice.sessionID {
            Task {
                var req = URLRequest(
                    url: AppConfig.gatewayBaseURL.appending(path: "/api/session/\(sid)/flush")
                )
                req.httpMethod = "POST"
                req.timeoutInterval = 3
                _ = try? await URLSession.shared.data(for: req)
            }
        }
        // 화면도 그 자리에서 말이 끝난 것으로 본다 — 입도 멈추고 말하기 영상도 끊긴다.
        SpeechActivity.shared.noteRemaining(0)
        speechDispatchDone = true
        if followupKind == "speaking" {
            playingFollowup = nil
            followupURL = nil
            followupKind = nil
        }
        // 다음 소리는 기다리지 않고 그대로 튼다.
        pickedFor = nil
    }

    /// 이번 턴의 음성을 재생한다.
    ///
    /// 발화 영상 길이는 여전히 글자 수로 추정한다. 오디오를 로드해야 정확한 길이를 알 수
    /// 있는데, 그걸 기다리면 영상이 그만큼 늦게 시작한다. 오디오와 영상은 각자 시작하고
    /// 각자 끝난다 — 입모양을 맞추는 구성이 아니라 어긋나도 티가 안 난다.
    private func speak(_ url: URL?) {
        speechPlayer?.pause()
        speechPlayer = nil
        guard let url else { return }

        let player = AVPlayer(url: url)
        player.isMuted = muted
        speechPlayer = player
        player.play()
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
        turnSeq += 1
        let turn = turnSeq
        subtitlePresenting = true
        Task { @MainActor in
            guard await presentCanonicalSubtitle(pending.reply, turn: turn) else { return }
            finishIfTurnsExhausted()
        }
    }

    /// 스트리밍 글자를 현재 문장 말풍선에 붙인다. 문장부호 뒤 공백이 도착하면 앞
    /// 문장을 확정하고 다음 글자부터 새 말풍선으로 바꾼다.
    private func revealSubtitle(_ text: String) {
        for sentence in subtitleTurn.append(text) {
            let id = appendMessage(fromMe: false, text: sentence)
            subtitleTurn.recordDisplayed(id: id, text: sentence)
        }
        provisionalSubtitle = subtitleTurn.current.isEmpty ? nil : subtitleTurn.current
    }

    /// 비스트리밍 응답과 마지막 대사도 같은 속도로 흘려보낸다. 모든 문장을 한 번에
    /// 배열에 넣으면 화면은 마지막 문장만 그리므로 앞 문장들이 사실상 사라진다.
    private func presentCanonicalSubtitle(_ text: String, turn: Int) async -> Bool {
        activePacer?.reset()
        activePacer = nil
        removeMessages(ids: subtitleTurn.cancel())
        provisionalSubtitle = nil

        let pacer = StreamTextPacer { [self] word in
            guard turn == turnSeq else { return }
            revealSubtitle(word)
        }
        activePacer = pacer
        pacer.append(text)
        pacer.finishInput()
        await pacer.drain()

        guard turn == turnSeq, pacer === activePacer else { return false }
        activePacer = nil
        for sentence in subtitleTurn.finish() {
            let id = appendMessage(fromMe: false, text: sentence)
            subtitleTurn.recordDisplayed(id: id, text: sentence)
        }
        provisionalSubtitle = nil
        subtitleTurn.complete()
        subtitlePresenting = false
        return true
    }

    private func removeMessages(ids: [Int]) {
        guard !ids.isEmpty else { return }
        let idSet = Set(ids)
        messages.removeAll { idSet.contains($0.id) }
        replyHistory.remove(messageIDs: ids)
    }

    /// 새 사용자 발화·오프닝·결말이 시작되면 펼치기 범위를 새 대화 턴으로 바꾼다.
    private func beginSubtitleTurn() {
        replyHistory.beginTurn()
    }

    private func invalidateOpening() {
        openingGeneration.invalidate()
        openingTask?.cancel()
        openingTask = nil
    }

    /// 마지막 턴의 답까지 듣고 나면 마지막 고백을 **요청한다.**
    ///
    /// 처음에는 이 화면에서 아무 일도 일어나지 않아 갇혔고, 다음에는 2.2초 뒤
    /// 저절로 결과로 넘어갔다. 지금은 마지막 대사를 곱씹을 시간을 준 뒤 고백 버튼만
    /// 보여 준다. 턴을 모두 쓴 뒤에는 더 대화할 수 없으므로 대기 선택지는 두지 않는다.
    private func finishIfTurnsExhausted() {
        guard result == nil, !finishing, !wrappingUp, !didConfess, turnsExhausted else { return }
        // 마지막 대사를 읽을 틈을 주고 나서 묻는다. 답이 뜨자마자 팝업으로 덮으면
        // 무슨 말을 들었는지 모른 채 선택부터 하게 된다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            guard result == nil, !finishing, !wrappingUp, !didConfess, !showConfessConfirm else { return }
            showWrapUpConfirm = true
        }
    }

    /// 지금 캐릭터가 먼저 말을 걸어도 되는가. 말하는 중·답 받는 중·자막이 흐르는 중·판이 끝나는 중이면 아니다.
    private var reactionQuiet: Bool {
        !isSending && !gate.open && !SpeechActivity.shared.isSpeaking && !subtitlePresenting
            && result == nil && !finishing && !wrappingUp && !turnsExhausted
            && creditBlock == nil
    }

    /// 사용자 행동을 보고 캐릭터가 먼저 한마디 건네기. 카메라가 켜져 있고 `quiet_seconds` 동안 조용했고
    /// 반응할 행동(`call.reaction.keys`)이 방금 보였을 때만 묻는다. 간격·스테이지 횟수는 서버가 센다 —
    /// 여기서는 간격만 미리 걸러 헛요청을 줄인다. 거절은 조용히 넘긴다. 턴을 쓰지 않는다.
    private func runReactionLoop() async {
        guard let id = callID else { return }
        var quietSince: Date?
        var lastAttempt: Date?
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard RemoteConfig.bool("call.reaction.enabled", fallback: false), camera.isOn else { continue }
            let now = Date()
            guard reactionQuiet else {
                quietSince = nil
                continue
            }
            let since = quietSince ?? now
            quietSince = since
            let quietSeconds = Double(max(0, RemoteConfig.int("call.reaction.quiet_seconds", fallback: 2)))
            guard now.timeIntervalSince(since) >= quietSeconds else { continue }
            let interval = Double(max(5, RemoteConfig.int("call.reaction.min_interval_seconds", fallback: 30)))
            if let lastAttempt, now.timeIntervalSince(lastAttempt) < interval { continue }
            let keys = Set(
                RemoteConfig.string("call.reaction.keys")
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
            )
            guard let observation = camera.reactionObservation(keys: keys) else { continue }
            lastAttempt = now
            let reply: CallSessionAPI.Reaction?
            do {
                reply = try await CallSessionAPI.reaction(
                    callID: id,
                    observation: observation,
                    ttsClientID: voice.isConnected ? voice.clientID : nil
                )
            } catch {
                // 크레딧 부족(402)만 여기로 온다. 다른 거절은 nil 로 조용히 넘어간다.
                enterCreditExhausted()
                continue
            }
            guard let reaction = reply, creditBlock == nil else { continue }
            // 답을 기다리는 사이 사용자가 말을 시작했으면 늦은 말이다(목소리는 응답보다 먼저 올 수 있어 사용자 쪽만 본다).
            guard !Task.isCancelled, !isSending, !gate.open else { continue }
            pendingAsides.append(reaction.asideToken)
            SpeechActivity.shared.expectSoon()
            beginSubtitleTurn()
            turnSeq += 1
            let turn = turnSeq
            subtitlePresenting = true
            _ = await presentCanonicalSubtitle(reaction.dialogue, turn: turn)
            if reaction.remaining == 0 { return }
        }
    }

    @discardableResult
    private func appendMessage(fromMe: Bool, text: String) -> Int {
        let message = ChatMessage(id: nextMessageID, fromMe: fromMe, text: text, kind: .call)
        nextMessageID += 1
        messages.append(message)
        replyHistory.record(messageID: message.id, fromMe: fromMe)
        return message.id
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

private struct WrapUpConfirmOverlay: View {
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(AppTheme.romancePink.opacity(0.18))
                        .frame(width: 74, height: 74)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(AppTheme.romancePink)
                }
                .padding(.top, 26)

                Text("마지막으로 고백할까요?")
                    .font(.app(22, weight: .black))
                    .foregroundStyle(AppTheme.primaryText)
                    .padding(.top, 16)

                Text(LocaleStore.text("{n}번의 대화를 모두 사용했어요.\n이제 마음을 전해 보세요.").replacingOccurrences(of: "{n}", with: "\(CallMission.turnLimit)"))
                    .font(.app(14, weight: .medium))
                    .foregroundStyle(AppTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.top, 9)

                Button("고백하기", action: onConfirm)
                    .font(.app(14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(AppTheme.romancePink, in: Capsule())
                .padding(.horizontal, 18)
                .padding(.top, 22)
                .padding(.bottom, 18)
            }
            .frame(maxWidth: 350)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(AppTheme.romancePink.opacity(0.2), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.3), radius: 30, y: 16)
            .padding(.horizontal, 28)
        }
        .zIndex(50)
    }
}

/// 결과 영상을 끝까지 보여준 뒤 축포와 함께 결과 문구를 띄운다.
private struct CallResultView: View {
    let outcome: CallResult
    /// 서버가 준 결말 영상. nil 이면 번들의 기본 영상으로 떨어진다.
    let videoURL: URL?
    let characterID: String
    let characterName: String
    /// 이번 통화로 통과한 단계. 보상 문구와 다음 미션을 여기서 뽑는다.
    let stage: Int

    /// 마지막 단계면 false. 다음 단계가 있을 때만 성공 연출 뒤 자동으로 넘어간다.
    let hasNextStage: Bool
    let onRetry: () -> Void
    /// 성공했을 때 새로 열린 단계를 확인하러 단계 선택 화면으로 돌아간다.
    let onNextStage: () -> Void
    /// 실패했을 때 프로필로 보낸다 — 뭘 좋아하는지 읽고 오라는 안내와 짝이다.
    let onProfile: () -> Void
    let onClose: () -> Void

    @State private var advancing = false
    @State private var finished = false
    /// 정산된 통화가 두 번 이상이면 성공·실패 모두 앱 안 피드백(FeedbackAPI)을 확인한다.
    @State private var feedbackAsk: FeedbackStatus?
    @State private var storeReviewAfterFeedback = false
    @State private var feedbackSent = false
    @State private var feedbackChecking = false
    @State private var pendingFeedbackExit: FailureExit?
    @Environment(\.requestReview) private var requestReview
    @State private var showFinalRelationshipReveal = false
    @State private var revealProfileURL: URL?

    private enum FailureExit { case close, profile }

    /// 제목 아래 한 줄. 성공은 마지막 단계(여자친구)만 있고, 실패는 프로필을 읽고 오라는 다음 행동.
    private var resultLine: String? {
        if outcome == .success { return CallMission.successLine(afterStage: stage) }
        let name: String = LocaleStore.preferred.hasPrefix("ko") ? characterName.withParticle("이", "가") : characterName
        return LocaleStore.text("프로필에서 {name} 좋아하는 걸 알아보고,\n그 이야기를 꺼내면 호감을 얻기 훨씬 쉬워요")
            .replacingOccurrences(of: "{name}", with: name)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // 소리를 끈다. 결말 영상에 붙은 오디오가 그대로 나면, 방금 끝난 통화의
            // 여운 위로 엉뚱한 소리가 얹힌다 — 통화는 여기서 끝난 자리다.
            OneShotVideoPlayerView(
                resourceName: outcome.resourceName, remoteURL: videoURL, isMuted: true
            ) {
                reveal()
            }
            .ignoresSafeArea()

            // 영상이 끝나면 화면을 살짝 눌러 문구가 읽히게 한다.
            if finished {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

            if finished, outcome == .success { MissionSuccessHalo() }

            if finished {
                resultCard
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
            }

            if advancing {
                ZStack {
                    AppTheme.background.ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 64, weight: .bold))
                            .foregroundStyle(AppTheme.romancePink)
                        Text(hasNextStage ? "새로운 이야기가 열려요" : "우리 이야기가 시작돼요")
                            .font(.app(20, weight: .bold))
                            .foregroundStyle(.black.opacity(0.85))
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.06)))
                .zIndex(5)
            }

            if showFinalRelationshipReveal {
                GirlfriendRevealView(profileURL: revealProfileURL, onDone: onClose)
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(10)
            }
        }
        .overlay(alignment: .topLeading) { if !showFinalRelationshipReveal { backButton } }
        .overlay(alignment: .bottomTrailing) {
            // 영상을 끝까지 안 보고도 결과를 볼 수 있는 길. 영상은 뒤에서 계속 흐른다.
            if !finished {
                skipButton
                    .transition(.opacity)
            }
        }
        // 성공 결과는 선택지를 묻지 않는다. 하트 연출을 충분히 보여 준 뒤
        // 자동으로 단계 선택 화면의 CLEAR → UNLOCK 연출로 이어 간다.
        .task(id: autoAdvanceKey) {
            guard finished, outcome == .success else { return }

            async let ask = Self.feedbackToAsk()
            try? await Task.sleep(for: .milliseconds(1_900))
            guard !Task.isCancelled else { return }
            // 피드백을 물으면 시트가 닫힐 때 이어 간다.
            if let status = await ask {
                feedbackAsk = status
                return
            }
            await advanceAfterSuccess()
        }
        .sheet(item: $feedbackAsk, onDismiss: {
            // 보상과 무관하게, 만족한 사람에게만 시스템 리뷰 창을 띄운다.
            if storeReviewAfterFeedback { requestReview() }
            // 안 내고 닫았으면 서버에 알린다 — 며칠 뒤·최대 세 번까지만 다시 묻는다.
            if !feedbackSent { Task { try? await FeedbackAPI.dismiss() } }
            if let exit = pendingFeedbackExit {
                pendingFeedbackExit = nil
                switch exit {
                case .close: onClose()
                case .profile: onProfile()
                }
            } else {
                Task { await advanceAfterSuccess() }
            }
        }) { status in
            FeedbackSheet(status: status) { rating in
                feedbackSent = true
                storeReviewAfterFeedback = FeedbackClaim.asksStoreReview(rating: rating)
            }
            .presentationDetents([.medium])
        }

        .task {
            guard let id = Int(characterID) else { return }
            revealProfileURL = try? await CharacterProfileAPI.fetch(characterID: id).photoURL
        }
    }

    /// 회원이고 서버가 묻자고 할 때만(`ask`). 서버가 정산 2회·재표시 간격을 판단한다.
    private static func feedbackToAsk() async -> FeedbackStatus? {
        guard !TokenStore.isGuest, TokenStore.accessToken != nil else { return nil }
        guard let status = try? await FeedbackAPI.status(), status.shouldAsk else { return nil }
        return status
    }

    private func leaveFailedResult(_ exit: FailureExit) {
        guard !feedbackChecking else { return }
        feedbackChecking = true
        Task {
            let status = await Self.feedbackToAsk()
            feedbackChecking = false
            if let status {
                pendingFeedbackExit = exit
                feedbackAsk = status
            } else {
                switch exit {
                case .close: onClose()
                case .profile: onProfile()
                }
            }
        }
    }

    private func advanceAfterSuccess() async {
        withAnimation(.easeInOut(duration: 0.65)) { advancing = true }
        try? await Task.sleep(for: .milliseconds(800))
        guard !Task.isCancelled else { return }
        if hasNextStage {
            onNextStage()
        } else {
            withAnimation(.easeInOut(duration: 0.5)) { showFinalRelationshipReveal = true }
        }
    }

    private var autoAdvanceKey: String {
        "\(outcome.rawValue)-\(finished)-\(hasNextStage)"
    }

    /// 결과 공개. 영상이 끝났을 때와 건너뛰기 버튼이 같은 길로 들어온다 —
    /// 건너뛴 뒤 영상이 끝나도 finished 가드가 있어 두 번 뜨지 않는다.
    private func reveal() {
        guard !finished else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { finished = true }
    }

    private var skipButton: some View {
        Button(action: reveal) {
            HStack(spacing: 6) {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 11, weight: .bold))
                Text("결과 바로 보기")
                    .font(.app(13, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(.black.opacity(0.45), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .padding(.trailing, 16)
        .padding(.bottom, 40)
    }

    /// 결과 화면에서 나가는 길. 다른 화면들과 같은 좌상단 꺾쇠다.
    ///
    /// 영상이 도는 동안에도 띄운다. 예전에는 영상이 끝나 카드가 떠야 버튼이 생겼는데,
    /// 재생이 끝났다는 신호가 안 오면 나갈 방법이 아예 없었다.
    ///
    /// 실패했을 때는 카드가 떠도 '다시 도전'(크레딧 소모)과 '프로필 보러가기'뿐이라
    /// 그냥 나가려는 사람이 갈 곳이 없었다 — 그 막다른 길도 이걸로 열린다.
    private var backButton: some View {
        Button(action: { if outcome == .fail { leaveFailedResult(.close) } else { onClose() } }) {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.black.opacity(0.4), in: Circle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    private var resultCard: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 10) {
                Image(systemName: outcome == .success ? "heart.fill" : "heart.slash.fill")
                    .font(.system(size: outcome == .success ? 88 : 40, weight: .bold))
                    .foregroundStyle(outcome == .success ? Self.romance : .white.opacity(0.5))
                    .shadow(color: outcome == .success ? Self.romance.opacity(0.6) : .clear,
                            radius: 18)

                Text(outcome == .success ? "미션 성공!" : LocaleStore.text("이번엔 아쉽게 됐어요"))
                    .font(.app(outcome == .success ? 36 : 26, weight: .black))
                    .foregroundStyle(.white)

                // 실패는 '다음에 또 해보라'로 끝내면 배울 게 없다.
                // 프로필을 읽고 오라는 구체적인 다음 행동을 준다.
                // 성공 뒤 한 줄은 마지막 단계(여자친구)만 — 없으면 자리도 두지 않는다.
                if let line = resultLine {
                    Text(line)
                        .font(.app(15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }
            }
            .padding(.horizontal, 28)

            Spacer()

            VStack(spacing: 10) {
                // 실패는 끝이 아니라 다시 시도할 수 있는 지점이다.
                if outcome == .fail {
                    Button(action: onRetry) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .bold))
                            Text("다시 도전하기")
                                .font(.app(16, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(AppTheme.callButtonGradient, in: Capsule())
                        .shadow(color: AppTheme.romancePink.opacity(0.3), radius: 10, y: 3)
                    }
                    .buttonStyle(SpringPressButtonStyle())
                }

                // 실패하면 그냥 내보내지 않고 위 안내대로 프로필로 보낸다.
                if outcome == .fail {
                    Button(action: { leaveFailedResult(.profile) }) {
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
                    .buttonStyle(SpringPressButtonStyle())
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }

    private static let romance = AppTheme.romancePink
}

/// 마지막 스테이지 성공 뒤에만 나타나는 관계 확정 화면.
/// 결과 영상 위에 배지를 덧씌우지 않고, 별도 화면에서 혜택을 순차 공개한다.
private struct GirlfriendRevealView: View {
    let profileURL: URL?
    let onDone: () -> Void
    @State private var revealed = false
    @State private var details = false
    private let ink = Color(red: 0.055, green: 0.055, blue: 0.08)
    private let warm = Color(red: 1, green: 0.82, blue: 0.71)
    private let benefits = [
        ("video", "언제든 통화", "더 편하게, 더 가까이"),
        ("sparkles", "특별한 순간", "통화 속 새로운 모습"),
        ("sun.max", "아침 인사", "모닝콜로 시작하는 하루"),
        ("play.rectangle", "새로운 장면", "대화 단계에 따라 달라지는 모습")
    ]
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                ink.ignoresSafeArea()
                AsyncImage(url: profileURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image("profile").resizable().scaledToFill()
                }
                .frame(width: geometry.size.width, height: geometry.size.height * 0.68)
                .clipped()
                .scaleEffect(revealed ? 1 : 1.08, anchor: .top)
                .overlay {
                    LinearGradient(colors: [.black.opacity(0.12), .clear, ink], startPoint: .top, endPoint: .bottom)
                }
                .ignoresSafeArea(edges: .top)

                RelationshipBloom().allowsHitTesting(false)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: geometry.size.height * (details ? 0.29 : 0.42))
                        HStack(spacing: 8) {
                            Capsule().fill(warm).frame(width: 22, height: 1)
                            Text("우리의 첫날").font(.app(12, weight: .semibold)).tracking(2)
                        }.foregroundStyle(warm)
                        Text("오늘부터,\n우리.")
                            .font(.app(46, weight: .bold)).tracking(-2).lineSpacing(-2)
                            .foregroundStyle(.white).padding(.top, 14)
                        Text("여자친구가 되었어요.\n서로의 하루에 조금 더 가까이.")
                            .font(.app(15)).foregroundStyle(.white.opacity(0.72))
                            .lineSpacing(5).padding(.top, 12)

                        if details {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                ForEach(Array(benefits.enumerated()), id: \.offset) { index, benefit in
                                    VStack(alignment: .leading, spacing: 7) {
                                        Image(systemName: benefit.0).font(.system(size: 20, weight: .light)).foregroundStyle(warm)
                                        Text(LocalizedStringKey(benefit.1)).font(.app(14, weight: .semibold)).foregroundStyle(.white)
                                        Text(LocalizedStringKey(benefit.2)).font(.app(11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
                                    .padding(14)
                                    .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
                                    .overlay { RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.10), lineWidth: 1) }
                                    .transition(.opacity.combined(with: .offset(y: 16)))
                                }
                            }.padding(.top, 26)

                            Button(action: onDone) {
                                HStack {
                                    Text("우리 이야기 시작하기").font(.app(15, weight: .bold))
                                    Spacer()
                                    Image(systemName: "arrow.right")
                                }
                                .foregroundStyle(ink).padding(.horizontal, 22).padding(.vertical, 16).frame(minHeight: 56)
                                .background(warm, in: Capsule())
                            }.buttonStyle(.plain).padding(.top, 24)
                        }
                    }
                    .padding(.horizontal, 26).padding(.bottom, 28)
                    .frame(minHeight: geometry.size.height, alignment: .top)
                }
                .opacity(revealed ? 1 : 0)
                .offset(y: revealed ? 0 : 20)

                HStack {
                    Spacer()
                    Button(action: onDone) {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white).frame(width: 44, height: 44)
                            .background(.black.opacity(0.25), in: Circle())
                    }.accessibilityLabel("닫기")
                }.padding(.horizontal, 16).padding(.top, 4)
            }
        }
        .task {
            withAnimation(.easeOut(duration: 1.2)) { revealed = true }
            try? await Task.sleep(for: .milliseconds(2_100))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.85, dampingFraction: 0.9)) { details = true }
        }
    }
}

/// 두 개의 빛 고리가 만나고 작은 별빛으로 퍼지는 관계 달성 연출.
private struct RelationshipBloom: View {
    @State private var bloom = false
    private let glow = Color(red: 1, green: 0.82, blue: 0.71)
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Circle().fill(glow.opacity(0.25)).frame(width: 260, height: 260).blur(radius: 70)
                    .scaleEffect(bloom ? 2 : 0.3).opacity(bloom ? 0 : 1)
                ForEach(0..<2, id: \.self) { index in
                    Circle().trim(from: 0.08, to: 0.92)
                        .stroke(glow.opacity(0.8), lineWidth: 1)
                        .frame(width: 120, height: 120)
                        .offset(x: bloom ? 0 : (index == 0 ? -65 : 65))
                        .scaleEffect(bloom ? 2.8 : 0.6)
                        .rotationEffect(.degrees(bloom ? Double(index * 120 + 70) : 0))
                        .opacity(bloom ? 0 : 1)
                }
                ForEach(0..<24, id: \.self) { index in
                    let angle = Double(index) / 24 * Double.pi * 2
                    let radius = CGFloat(100 + index % 5 * 24)
                    Circle().fill(index.isMultiple(of: 3) ? .white : glow)
                        .frame(width: index.isMultiple(of: 3) ? 4 : 2, height: index.isMultiple(of: 3) ? 4 : 2)
                        .offset(x: bloom ? cos(angle) * radius : 0, y: bloom ? sin(angle) * radius : 0)
                        .opacity(bloom ? 0 : 1)
                }
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height * 0.40)
        }
        .blendMode(.screen)
        .onAppear { withAnimation(.easeOut(duration: 2.3)) { bloom = true } }
    }
}

#if DEBUG
/// 마지막 스테이지의 관계 확정 화면만 빠르게 검수하는 전용 입구.
struct DebugFinalStageSuccessScreen: View {
    private let characterName = "이서연"

    var body: some View {
        CallResultView(
            outcome: .success,
            videoURL: nil,
            characterID: "2",
            characterName: characterName,
            stage: 3,
            hasNextStage: false,
            onRetry: {},
            onNextStage: {},
            onProfile: {},
            onClose: {}
        )
    }
}

/// 실제 통화의 고백 확인부터 성공 결과, 다음 스테이지 해금까지 녹화하는 시연 루트.
struct DebugCallConfessionSuccessScreen: View {
    private enum Phase {
        case call
        case stages
    }

    private let character = Character(
        id: "2",
        name: "이서연",
        handle: "seoyeon",
        desc: "필름 카메라로 순간을 기록해요.",
        followers: "",
        posts: 0,
        online: true,
        hue: 0.94
    )

    private let stage = CallStage(
        index: 2,
        name: "썸타는 중",
        isUnlocked: true,
        isCleared: false,
        previousName: "알아가는 중"
    )

    @State private var phase: Phase = .call
    @State private var unlockTransition = StageUnlockTransition(
        completedStageIndex: 2,
        unlockedStageIndex: 3
    )

    var body: some View {
        Group {
            switch phase {
            case .call:
                VideoCallView(
                    character: character,
                    stage: stage,
                    onBack: {},
                    onNextStage: { _ in phase = .stages }
                )
            case .stages:
                CallStagePickerView(
                    character: character,
                    unlockTransition: unlockTransition,
                    // 시연은 서버 진행도를 바꾸지 않으므로 열린 카드 상태를 유지한다.
                    onUnlockAnimationFinished: {},
                    onBack: {},
                    onStart: { _ in }
                )
            }
        }
    }
}

/// 통화를 끝까지 진행하지 않고도 실제 성공 결과 화면을 확인하는 디자인 검수용 입구.
/// 앱 루트가 `DOKILABS_DEBUG_SCREEN=call-stage-success`일 때만 이 화면을 연다.
struct DebugCallStageSuccessScreen: View {
    private enum Phase {
        case result
        case stages
    }

    private let character = Character(
        id: "2",
        name: "이서연",
        handle: "seoyeon",
        desc: "필름 카메라로 순간을 기록해요.",
        followers: "",
        posts: 0,
        online: true,
        hue: 0.94
    )

    @State private var phase: Phase = .result
    @State private var unlockTransition: StageUnlockTransition? = StageUnlockTransition(
        completedStageIndex: 2,
        unlockedStageIndex: 3
    )

    var body: some View {
        Group {
            switch phase {
            case .result:
                CallResultView(
                    outcome: .success,
                    videoURL: nil,
                    characterID: character.id,
                    characterName: character.name,
                    stage: 2,
                    hasNextStage: true,
                    onRetry: {},
                    onNextStage: { phase = .stages },
                    onProfile: {},
                    onClose: {}
                )
            case .stages:
                CallStagePickerView(
                    character: character,
                    unlockTransition: unlockTransition,
                    // 검수 화면은 서버 진행도를 쓰지 않으므로 방금 열린 상태를 유지한다.
                    onUnlockAnimationFinished: {},
                    onBack: {},
                    onStart: { _ in }
                )
            }
        }
    }
}
#endif


/// 양 플랫폼 성공 화면에 동일하게 사용하는 큰 파동과 하트 입자.
private struct MissionSuccessHalo: View {
    @State private var expanded = false
    var body: some View {
        ZStack {
            RadialGradient(colors: [AppTheme.romancePink.opacity(0.4), .clear], center: .center, startRadius: 20, endRadius: 340)
            ForEach(0..<3, id: \.self) { index in
                Circle().stroke(AppTheme.romancePink.opacity(0.7), lineWidth: 2)
                    .frame(width: 140, height: 140)
                    .scaleEffect(expanded ? 4.5 : 0.3)
                    .opacity(expanded ? 0 : 1)
                    .animation(.easeOut(duration: 1.4).delay(Double(index) * 0.12), value: expanded)
            }
            ForEach(0..<24, id: \.self) { index in
                let angle = Double(index) / 24 * Double.pi * 2
                let radius = CGFloat(170 + index % 3 * 24)
                Image(systemName: "heart.fill")
                    .font(.system(size: CGFloat(14 + index % 3 * 4)))
                    .foregroundStyle(index.isMultiple(of: 2) ? AppTheme.romancePink : .white)
                    .offset(x: expanded ? cos(angle) * radius : 0, y: expanded ? sin(angle) * radius : 0)
                    .scaleEffect(expanded ? 1.1 : 0.2)
                    .opacity(expanded ? 0 : 1)
                    .animation(.easeOut(duration: 1.5).delay(Double(index % 4) * 0.05), value: expanded)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { expanded = true }
    }
}

/// 통화 화면 영상 배속. 서버 app_config `call.video_rate` JSON 을 읽는다.
///
/// `{"default": 1.25, "characters": {"12": 1.1, "9": 1.3}}` — 둘 다 생략할 수 있다.
/// `characters` 키는 "캐릭터id" 또는 "캐릭터id:단계"(예: "5:2").
/// 캐릭터·단계 값 → 캐릭터 값 → default 순으로 보고, 0.5~2.0 밖이거나 숫자가 아니면 없는 것으로 친다.
/// 끝내 없으면 nil — 부르는 쪽이 지금 상수(감정·행동 1.4, 대기·발화 원속도)로 돈다.
/// 발화(말하기) 클립은 값이 있어도 원속도다 — 입 모양이 소리와 맞아야 한다.
enum CallVideoRate {
    static let validRange: ClosedRange<Double> = 0.5...2.0

    static func current(characterID: String, stage: Int?) -> Float? {
        resolve(json: RemoteConfig.string("call.video_rate"), characterID: characterID, stage: stage)
    }

    /// 단계를 모르면 stage 를 nil 로 넘긴다 — 캐릭터 값으로 떨어진다.
    static func resolve(json: String, characterID: String, stage: Int? = nil) -> Float? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        func rate(_ value: Any?) -> Float? {
            guard let number = value as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID()
            else { return nil }
            let v = number.doubleValue
            return v.isFinite && validRange.contains(v) ? Float(v) : nil
        }
        if let characters = object["characters"] as? [String: Any] {
            if let stage, let r = rate(characters["\(characterID):\(stage)"]) { return r }
            if let r = rate(characters[characterID]) { return r }
        }
        return rate(object["default"])
    }
}
