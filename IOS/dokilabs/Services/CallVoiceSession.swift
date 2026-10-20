import Combine
import Foundation

/// 통화 음성 회선. 화면은 이것만 본다 — 소리가 WebRTC 로 오든 WebSocket 으로 오든 같다.
///
/// - `WsVoiceSession`: WebSocket 하나로 음성·마이크·ctrl 을 주고받는다(기본).
/// - `RtcVoiceSession`: 예전 WebRTC 회선. 원격 설정 `call.voice_transport = webrtc` 일 때만 쓴다.
///
/// 둘 다 `clientID` 를 게이트웨이에 등록하고, 대화 턴의 `tts_client_id` 로 그 값을 실어 보내면
/// 서버 사슬(api → chat-svc → voice-svc)이 이 회선으로 목소리를 흘려보낸다. `sessionID` 로 부르는
/// 게이트웨이 HTTP(`/flush`, `/api/sessions`)는 두 회선 모두 같은 세션 표를 쓰므로 그대로 통한다.
@MainActor
class CallVoiceSession: NSObject, ObservableObject {
    /// 이 회선을 가리키는 이름. 세션보다 오래 산다 — 망이 끊겨 세션이 갈려도 서버는 이 값으로 같은
    /// 사용자를 찾는다.
    let clientID: String

    @Published var state: String = "idle"
    @Published var isConnected = false

    /// 게이트웨이가 발급한 세션 id. 끼어들기(`/flush`)와 말하는 중 확인(`/api/sessions`)에 쓴다.
    var sessionID: String?

    /// 받아쓴 문장이 갱신될 때마다 불린다. (문장, 확정 여부, 검토 필요)
    var onTranscript: ((String, Bool, Bool) -> Void)?
    /// 게이트웨이는 공급사 오류 전문 대신 화면에 보여도 되는 문장만 보낸다.
    var onTranscriptError: ((String) -> Void)?

    init(clientID: String) {
        self.clientID = clientID
        super.init()
    }

    /// 회선을 연다. 붙으면 `isConnected` 가 참이 된다.
    func connect() async {}

    /// 받는 소리를 끈다(`true`) / 다시 듣는다(`false`). 끼어들 때 끄고, 새 턴이 접수되면 켠다.
    func setMuted(_ muted: Bool) {}

    /// 통화 내내 마이크를 듣기만 한다 — 받아쓰기 구간을 여는 판단(VoiceGate)이 소리를 들어야 한다.
    func beginListening() {}

    /// 듣기를 멈춘다. 통화 화면을 나갈 때.
    func endListening() {}

    func setAsrLanguage(_ language: String?) {}

    /// 받아쓰기 구간을 여닫는다. 회선은 통화 내내 열려 있고 받아쓰기는 이 구간에만 돈다.
    func setDictating(_ on: Bool) {}

    func close() {}

    static func asrCtrlPayload(_ on: Bool, language: String?) -> [String: String] {
        var payload = ["event": on ? "asr_start" : "asr_stop"]
        if on, let language, !language.isEmpty { payload["language"] = language }
        return payload
    }

    /// 원격 설정 `call.voice_transport` 로 회선 종류를 고른다(Android `CallVoices` 와 같은 키).
    /// 못 받거나 모르는 값이면 WebSocket — 앱 재배포 없이 `webrtc` 로 되돌릴 수 있다.
    static func make(clientID: String) -> CallVoiceSession {
        if RemoteConfig.string("call.voice_transport").lowercased() == "webrtc" {
            return RtcVoiceSession(clientID: clientID)
        }
        return WsVoiceSession(clientID: clientID)
    }
}
