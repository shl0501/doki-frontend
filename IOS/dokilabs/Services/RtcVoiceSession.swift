import AVFoundation
import Combine
import Foundation
import WebRTC

/// 통화 음성을 WebRTC 로 받는 회선.
///
/// 지금까지는 서버가 mp3 를 다 만들어 S3 에 올리고 앱이 그 URL 을 받아 틀었다. 한 턴에
/// 4.3초가 그 만드는 시간이라, 말이 끝나고 나서야 소리가 시작됐다. 스트리밍으로 바꾸면
/// 첫 소리까지 1초대다 — 다 만들 때까지 기다리지 않고 나오는 대로 흘려보내기 때문이다.
///
/// 세션은 **앱이 연다.** 게이트웨이가 offer 를 만들 수 없어서다(WebRTC 는 부르는 쪽이
/// offer 를 낸다). 대신 무엇을 말할지는 서버가 정한다 — 앱은 회선만 열어 두고 기다린다.
///
/// 순서:
///   1. `/api/config`   어느 인스턴스에 붙고 어떤 ICE 를 쓸지 배정받는다
///   2. `/api/session`  offer 를 보내고 answer 와 session_id 를 받는다
///   3. 다리에 등록      client_id → session_id. 이걸 알아야 서버가 발화를 쏜다
@MainActor
final class RtcVoiceSession: NSObject, ObservableObject {
    /// 이 회선을 가리키는 이름. 세션보다 오래 살아야 해서 앱이 만든다 —
    /// 망이 끊겨 세션이 갈려도 서버는 이 값으로 같은 사용자를 찾는다.
    let clientID: String

    @Published private(set) var state: String = "idle"
    @Published private(set) var isConnected = false

    private let reconnectSleep: @Sendable (TimeInterval) async throws -> Void
    private let transport: URLSession
    private var peer: RTCPeerConnection?
    /// 지금까지 모인 ICE 후보 수. 수집을 언제 끊을지 여기서 판단한다.
    private var gatheredCandidates = 0
    /// 게이트웨이가 발급한 세션 id. 끼어들기로 하던 말을 버릴 때(`/flush`) 이 값이
    /// 필요하다 — 게이트웨이는 client_id 가 아니라 session_id 로 세션을 찾는다.
    private(set) var sessionID: String?

    /// 올려 보내는 마이크. 말할 구간에만 켠다.
    private var micTrack: RTCAudioTrack?
    /// 받아쓴 글자가 돌아오는 통로.
    private var ctrlChannel: RTCDataChannel?
    private var asrLanguage: String?
    /// 받아쓴 문장이 갱신될 때마다 불린다. (문장, 확정 여부)
    var onTranscript: ((String, Bool, Bool) -> Void)?
    /// 게이트웨이는 공급사 오류 전문 대신 화면에 보여도 되는 문장만 보낸다.
    /// 실패를 빈 자막으로 취급하면 VoiceGate가 계속 새 구간을 열어 같은 요청을
    /// 반복하므로, 자막과 별도 통로로 올린다.
    var onTranscriptError: ((String) -> Void)?
    private var instanceURL: String?

    /// 다시 붙는 중인가. 겹쳐 돌면 회선이 두 개 생긴다.
    private var reconnecting = false
    /// 연이어 몇 번 실패했나. 간격을 늘리는 데 쓴다.
    private var reconnectAttempts = 0
    /// 사용자가 통화를 나갔다. 나간 뒤에 재연결이 돌면 유령 회선이 남는다.
    private var closedByUser = false
    private var connectionEpoch = UUID()
    private var connecting = false

    /// 마이크를 안 여는 오디오 장치. 팩토리가 약하게 잡을 수 있어 여기서 붙들어 둔다.
    private static let audioDevice = CallAudioDevice()

    private static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        // audioDevice 를 주는 게 핵심이다. 안 주면 WebRTC 가 기본 ADM 을 쓰고,
        // 그 ADM 은 AUVoiceIO(음성처리 유닛)를 초기화하다 시뮬레이터에서 abort 한다.
        return RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory(),
            audioDevice: audioDevice
        )
    }()

    init(clientID: String, transport: URLSession = .shared,
         reconnectSleep: @escaping @Sendable (TimeInterval) async throws -> Void = {
             try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000))
         }) {
        self.reconnectSleep = reconnectSleep
        self.transport = transport
        self.clientID = clientID
        super.init()
    }


    /// 진행 상황을 서버에도 남긴다.
    ///
    /// 어디까지 갔는지 남긴다. 예전에는 다리에도 한 줄씩 보냈는데, 그 다리를
    /// 걷어내면서 콘솔만 남겼다.
    private nonisolated func trace(_ step: String) {
        print("[rtc] \(step)")
    }

    // MARK: - 열기

    func connect() async {
        await connect(epoch: UUID())
    }

    private func connect(epoch: UUID) async {
        guard peer == nil, !connecting, !Task.isCancelled else { return }
        connectionEpoch = epoch
        connecting = true
        closedByUser = false
        defer { if connectionEpoch == epoch { connecting = false } }

        // 시뮬레이터에서도 연다.
        //
        // 예전에는 여기서 막았다 — WebRTC 기본 오디오 장치가 음성처리 유닛(AUVoiceIO)을
        // 초기화하다 시뮬레이터에서 abort 했기 때문이다. 지금은 마이크를 안 여는
        // CallAudioDevice 를 끼워서 그 경로를 아예 타지 않는다.
        state = "연결 중"

        do {
            trace("연결 시작 client=\(clientID)")
            let config = try await fetchConfig()
            try requireCurrent(epoch)
            trace("config ice=\(config.iceServers.count)")
            let pc = try makePeer(ice: config.iceServers)
            peer = pc

            // **마이크를 실어 보낸다.** 예전에는 받기만 했다(`recvOnly`) — 사용자
            // 발화가 텍스트뿐이라 보낼 것이 없었다. 이제 게이트웨이가 이 트랙을
            // 받아쓰기로 흘리므로 양방향으로 연다.
            //
            // 게이트웨이는 우리가 보낸 방향을 보고 답한다. 옛 앱이 `recvOnly` 로
            // 오면 지금까지처럼 내려보내기만 하므로, 이 변경이 옛 클라이언트를
            // 깨지 않는다.
            let audioSource = Self.factory.audioSource(with: nil)
            let micTrack = Self.factory.audioTrack(with: audioSource, trackId: "mic0")
            micTrack.isEnabled = false  // 말할 구간에만 켠다 — 아래 setMicEnabled
            self.micTrack = micTrack
            pc.addTransceiver(with: micTrack, init: {
                let t = RTCRtpTransceiverInit()
                t.direction = .sendRecv
                return t
            }())

            // 받아쓴 글자가 이 통로로 돌아온다. 게이트웨이가 라벨 "ctrl" 만 받는다.
            let ctrlConfig = RTCDataChannelConfiguration()
            ctrlConfig.isOrdered = true
            if let ch = pc.dataChannel(forLabel: "ctrl", configuration: ctrlConfig) {
                ch.delegate = self
                self.ctrlChannel = ch
            }

            let offer = try await pc.offer(for: .init(mandatoryConstraints: nil, optionalConstraints: nil))
            try requireCurrent(epoch)
            try await pc.setLocalDescription(offer)
            try requireCurrent(epoch)
            // 후보를 다 모은 뒤 한 번에 보낸다(비-trickle). 게이트웨이가 그 형태를 받는다.
            try await waitForGathering(pc, epoch: epoch)
            try requireCurrent(epoch)

            trace("후보수집 \(pc.iceGatheringState.rawValue)")
            let answer = try await openSession(sdp: pc.localDescription?.sdp ?? offer.sdp)
            try requireCurrent(epoch)
            trace("세션 \(answer.sessionID) @ \(answer.instanceURL)")
            sessionID = answer.sessionID
            instanceURL = answer.instanceURL
            try await pc.setRemoteDescription(
                RTCSessionDescription(type: .answer, sdp: answer.sdp)
            )

            try requireCurrent(epoch)
            // answer를 적용한 것은 협상을 시작했다는 뜻일 뿐, 미디어 경로가 연결된
            // 것이 아니다. 여기서 성공으로 간주해 재시도 횟수를 0으로 만들면 ICE가
            // 실패할 때마다 영원히 1초 간격으로 새 TURN 할당을 만들고 포트를 고갈시킨다.
            state = "연결 중"
        } catch {
            guard connectionEpoch == epoch, !closedByUser else { return }
            if error is CancellationError {
                teardown()
                state = "idle"
                return
            }
            trace("실패: \(error)")
            state = "실패: \(error.localizedDescription)"
            // close() 가 아니라 teardown() — close 는 "사용자가 나갔다"로 기록돼
            // 재연결까지 막는다. 여기는 실패지 이탈이 아니다.
            teardown()
        }
    }

    private func requireCurrent(_ epoch: UUID) throws {
        try Task.checkCancellation()
        guard connectionEpoch == epoch, !closedByUser else { throw CancellationError() }
    }

    /// 지금 들어오는 소리를 끊는다(`true`) / 다시 듣는다(`false`).
    ///
    /// 서버의 gateway flush와 별개로 로컬 수신 트랙을 즉시 끈다.
    /// 이미 도착한 오디오도 재생되지 않도록 수신 측에서 차단한다.
    ///
    /// 사용자가 끼어들었을 때 부르고, 다음 턴이 접수되면 다시 켠다.
    func setMuted(_ muted: Bool) {
        guard let peer else {
            trace("소리 \(muted ? "끔" : "켬") 실패 — 회선 없음")
            return
        }
        var touched = 0
        for receiver in peer.receivers {
            guard let track = receiver.track as? RTCAudioTrack else { continue }
            track.isEnabled = !muted
            touched += 1
        }
        trace("소리 \(muted ? "끔" : "켬") 트랙=\(touched) 수신기=\(peer.receivers.count)")
    }

    /// 통화 내내 마이크를 듣기만 한다 — 보내지는 않는다.
    ///
    /// 받아쓰기 구간을 여는 판단(`VoiceGate`)이 소리를 들어야 하는데, WebRTC 는
    /// 실제로 보낼 때가 되어야 녹음을 켠다. 그 사이의 교착을 이걸로 끊는다.
    func beginListening() { Self.audioDevice.beginMonitoring() }

    /// 듣기를 멈춘다. 통화 화면을 나갈 때.
    func endListening() { Self.audioDevice.endMonitoring() }

    /// 말할 구간을 연다/닫는다.
    ///
    /// 회선은 통화 내내 열려 있지만 **받아쓰기는 이 구간에만** 돈다. 늘 받아쓰면
    /// 옆사람 말이나 TV 소리가 한 턴을 먹는데, 한 통화가 열 턴뿐이라 그 한 번이
    /// 판을 끝낸다. 요금도 통화 시간만큼 나간다.
    func setAsrLanguage(_ language: String?) {
        asrLanguage = language
    }

    static func asrCtrlPayload(_ on: Bool, language: String?) -> [String: String] {
        var payload = ["event": on ? "asr_start" : "asr_stop"]
        if on, let language, !language.isEmpty { payload["language"] = language }
        return payload
    }

    func setDictating(_ on: Bool) {
        micTrack?.isEnabled = on
        sendCtrl(Self.asrCtrlPayload(on, language: asrLanguage))
    }

    private func sendCtrl(_ payload: [String: Any]) {
        // 조용히 실패하지 않는다. 채널이 아직 안 열렸으면 그 사실이 보여야
        // "마이크는 켜지는데 아무 일도 안 난다"의 원인을 찾을 수 있다.
        guard let ch = ctrlChannel else {
            trace("ctrl 없음 — \(payload)")
            return
        }
        guard ch.readyState == .open else {
            trace("ctrl 안 열림(\(ch.readyState.rawValue)) — \(payload)")
            return
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        ch.sendData(RTCDataBuffer(data: data, isBinary: false))
        trace("ctrl 보냄 \(payload)")
    }

    func close() {
        closedByUser = true
        connectionEpoch = UUID()
        connecting = false
        reconnecting = false
        teardown()
        state = "idle"
    }

    /// 회선만 걷는다. `close()`와 달리 "사용자가 나갔다"는 표시를 남기지 않아,
    /// 재연결이 이 위에 새 회선을 세울 수 있다.
    private func teardown() {
        peer?.close()
        peer = nil
        gatheredCandidates = 0
        sessionID = nil
        instanceURL = nil
        isConnected = false
    }

    /// 끊긴 회선을 걷고 다시 연다.
    ///
    /// 게이트웨이는 세션을 1분 유예로 잡아 둔다(grace). 그 안에 다시 붙으면 서버
    /// 쪽 발화 경로가 그대로 이어진다 — 실제로 회선이 죽은 채 5턴을 대화하는 동안
    /// 소리만 조용히 사라진 일이 있었다. 화면은 멀쩡해서 사용자는 알 길이 없었다.
    func scheduleReconnect() {
        guard !reconnecting, !closedByUser else { return }
        reconnecting = true
        reconnectAttempts += 1
        // 1초 → 2초 → 4초, 상한 8초. 게이트웨이 유예가 60초라 서두를 것 없고,
        // 너무 촘촘하면 죽은 네트워크에 요청만 쌓인다.
        let delay = min(pow(2.0, Double(reconnectAttempts - 1)), 8.0)
        trace("재연결 \(reconnectAttempts)회차 — \(Int(delay))초 뒤")
        let epoch = connectionEpoch
        Task {
            try? await reconnectSleep(delay)
            guard connectionEpoch == epoch, !closedByUser, !Task.isCancelled else { return }
            teardown()
            reconnecting = false
            let attemptEpoch = UUID()
            await connect(epoch: attemptEpoch)
            guard connectionEpoch == attemptEpoch, !closedByUser else { return }
            // connect 가 실패하면 상태 델리게이트를 타지 않으므로 여기서 다시 건다.
            if !isConnected { scheduleReconnect() }
        }
    }

    // MARK: - 조각들

    private struct GatewayConfig: Decodable {
        struct Server: Decodable {
            let urls: String
            let username: String?
            let credential: String?
        }
        let iceServers: [Server]
        let instanceURL: String?

        enum CodingKeys: String, CodingKey {
            case iceServers = "ice_servers"
            case instanceURL = "instance_url"
        }
    }

    private func fetchConfig() async throws -> GatewayConfig {
        let url = AppConfig.gatewayBaseURL.appending(path: "/api/config")
        let (data, _) = try await transport.data(from: url)
        return try JSONDecoder().decode(GatewayConfig.self, from: data)
    }

    private func makePeer(ice: [GatewayConfig.Server]) throws -> RTCPeerConnection {
        let config = RTCConfiguration()
        config.iceServers = ice.map {
            RTCIceServer(urlStrings: [$0.urls], username: $0.username, credential: $0.credential)
        }
        config.sdpSemantics = .unifiedPlan
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = Self.factory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            throw NSError(domain: "rtc", code: -1, userInfo: [NSLocalizedDescriptionKey: "PeerConnection 생성 실패"])
        }
        return pc
    }

    /// 후보 수집을 기다리되 **오래 기다리지 않는다.**
    ///
    /// TURN relay 후보는 라우팅 안 되는 인터페이스 때문에 수집이 영영 안 끝날 수
    /// 있고, 그러면 예전 코드는 상한 5초를 매번 다 태웠다 — 통화 초반 메시지가
    /// 전부 mp3 폴백(+1.6초)을 무는 원인이었다. 로컬 게이트웨이는 호스트 후보만
    /// 있어도 붙으므로, 후보가 하나라도 모이면 0.3초 여유만 주고 진행한다.
    private func waitForGathering(_ pc: RTCPeerConnection, epoch: UUID) async throws {
        var waited = 0
        while waited < 50 {
            try requireCurrent(epoch)
            if pc.iceGatheringState == .complete { return }
            if gatheredCandidates > 0, waited >= 5 { return }   // 후보 있음 + 0.5초 경과
            try await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
    }

    private struct SessionAnswer {
        let sdp: String
        let sessionID: String
        let instanceURL: String
    }

    private func openSession(sdp: String) async throws -> SessionAnswer {
        let body: [String: Any] = ["sdp": sdp, "type": "offer", "client_id": clientID]
        let json = try await post(AppConfig.gatewayBaseURL.appending(path: "/api/session"), body)
        guard
            let answerSDP = json["sdp"] as? String,
            let sid = json["session_id"] as? String
        else { throw NSError(domain: "rtc", code: -2, userInfo: [NSLocalizedDescriptionKey: "answer 형식 오류"]) }
        let instance = json["instance_url"] as? String ?? AppConfig.gatewayBaseURL.absoluteString
        return SessionAnswer(sdp: answerSDP, sessionID: sid, instanceURL: instance)
    }

    @discardableResult
    private func post(_ url: URL, _ body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await transport.data(for: request)
        guard
            let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
        else {
            let text = String(data: data, encoding: .utf8)?.prefix(200) ?? ""
            throw NSError(domain: "rtc", code: -3, userInfo: [NSLocalizedDescriptionKey: String(text)])
        }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}

// MARK: - RTCPeerConnectionDelegate

extension RtcVoiceSession: RTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        trace("상태 \(newState.rawValue)")
        Task { @MainActor in
            guard peer === pc, !closedByUser else { return }
            isConnected = newState == .connected
            if newState == .connected {
                reconnectAttempts = 0
            }
            state = switch newState {
            case .connected: "연결됨"
            case .connecting: "연결 중"
            case .failed: "실패"
            case .disconnected: "끊김"
            case .closed: "종료"
            default: "대기"
            }
            // 끊기면 다시 붙는다. 상태를 적기만 하던 시절에는 회선이 죽은 채
            // 대화가 이어졌고, 소리만 조용히 사라졌다.
            //
            // .disconnected 는 ICE 가 스스로 복구하기도 해서 바로 걷지 않는다 —
            // 잠깐의 네트워크 출렁임에 회선을 갈아엎으면 오히려 끊김이 길어진다.
            // .failed/.closed 는 WebRTC 가 포기한 것이라 새로 여는 수밖에 없다.
            if newState == .failed || newState == .closed {
                scheduleReconnect()
            }
        }
    }

    nonisolated func peerConnection(_: RTCPeerConnection, didChange _: RTCSignalingState) {}
    nonisolated func peerConnection(_: RTCPeerConnection, didAdd _: RTCMediaStream) {}
    nonisolated func peerConnection(_: RTCPeerConnection, didRemove _: RTCMediaStream) {}
    nonisolated func peerConnectionShouldNegotiate(_: RTCPeerConnection) {}
    nonisolated func peerConnection(_: RTCPeerConnection, didChange _: RTCIceConnectionState) {}
    nonisolated func peerConnection(_: RTCPeerConnection, didChange _: RTCIceGatheringState) {}
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didGenerate _: RTCIceCandidate) {
        Task { @MainActor in
            guard peer === pc, !closedByUser else { return }
            gatheredCandidates += 1
        }
    }
    nonisolated func peerConnection(_: RTCPeerConnection, didRemove _: [RTCIceCandidate]) {}
    nonisolated func peerConnection(_: RTCPeerConnection, didOpen _: RTCDataChannel) {}
}

// MARK: - RTCDataChannelDelegate

extension RtcVoiceSession: RTCDataChannelDelegate {
    nonisolated func dataChannelDidChangeState(_ channel: RTCDataChannel) {}

    /// 게이트웨이가 받아쓴 글자를 보낸다.
    ///
    ///     {"event":"asr","text":"아까 네가 말한","final":false}
    ///
    /// `final` 이 오면 그 문장으로 확정한다. 그전까지는 말하는 동안 자라는 중간
    /// 결과라 화면에 비추기만 한다.
    nonisolated func dataChannel(_ channel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
        guard !buffer.isBinary,
              let obj = try? JSONSerialization.jsonObject(with: buffer.data) as? [String: Any],
              let event = obj["event"] as? String
        else { return }
        if event == "asr_error" {
            let message = obj["message"] as? String ?? "음성을 글로 바꾸지 못했어요."
            Task { @MainActor in self.onTranscriptError?(message) }
            return
        }
        guard event == "asr" else { return }
        let text = obj["text"] as? String ?? ""
        let isFinal = obj["final"] as? Bool ?? false
        let review = obj["review"] as? Bool ?? false
        Task { @MainActor in self.onTranscript?(text, isFinal, review) }
    }
}
