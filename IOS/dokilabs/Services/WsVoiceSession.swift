import AVFoundation
import Foundation
import os

/// 통화 음성을 **WebSocket 하나로** 주고받는 회선(게이트웨이 `/api/ws`).
///
/// WebRTC 회선(`RtcVoiceSession`)은 TURN 을 거쳐야만 열려서, 네트워크·라이브러리에 따라 회선이
/// 안 열리는 일이 있었다(Android 는 실기기에서 무음이었다, 2026-10-20). WebSocket 은 앱이 쓰는
/// HTTPS 와 같은 길(443)이라 API 가 닿는 곳이면 음성도 닿는다. Android `WsVoiceSession.kt` 와
/// 같은 선로를 쓴다:
///
/// - 열면 `open{client_id, resume?}` 을 보내고 `hello{session_id, resume_token}` 을 받는다
/// - 내려오는 바이너리 = 캐릭터 음성, 24kHz 모노 s16le 20ms. 서버가 실시간으로 맞춰 보낸다
/// - 올려 보내는 바이너리 = 마이크, 같은 형식. **받아쓰기 구간에만** 보낸다
/// - 텍스트 = asr_start/asr_stop/flush/close 와 asr/asr_error/flushed 등 이벤트
///
/// 끊기면 1·2·4·8초로 다시 붙고 resume 토큰으로 같은 세션을 이어받는다(서버 유예 60초).
@MainActor
final class WsVoiceSession: CallVoiceSession {
    private let audio = WsCallAudio()
    private let urlSession = URLSession(configuration: .default)
    private var task: URLSessionWebSocketTask?
    /// 지금 붙어 있는 소켓 번호. 낡은 소켓의 늦은 콜백이 새 연결을 헐지 않게 한다.
    private var generation = 0
    private var resumeToken: String?
    private var closedByUser = false
    private var dictating = false
    private var asrLanguage: String?
    private var reconnectAttempts = 0
    private var reconnectTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?

    private var wsURL: URL {
        var parts = URLComponents(
            url: AppConfig.gatewayBaseURL.appending(path: "/api/ws"), resolvingAgainstBaseURL: false
        )!
        parts.scheme = parts.scheme == "http" ? "ws" : "wss"
        return parts.url!
    }

    private nonisolated func trace(_ step: String) {
        print("[ws] \(step)")
    }

    // MARK: - 열기·닫기

    override func connect() async {
        guard task == nil else { return }
        closedByUser = false
        state = "연결 중"
        audio.startPlayback()
        if await openSocket() == false { scheduleReconnect() }
    }

    override func close() {
        closedByUser = true
        reconnectTask?.cancel()
        reconnectTask = nil
        generation += 1
        if let task {
            // 끊긴 것과 달리 서버가 이어받기를 기다리지 않게 알린다.
            task.send(.string(#"{"event":"close"}"#)) { _ in }
            task.cancel(with: .normalClosure, reason: nil)
        }
        teardownSocket()
        audio.stopAll()
        sessionID = nil
        resumeToken = nil
        state = "idle"
    }

    private func teardownSocket() {
        pingTask?.cancel()
        pingTask = nil
        task = nil
        audio.socket = nil
        isConnected = false
    }

    /// 소켓을 열고 hello 를 받을 때까지 기다린다. 이어받을 세션이 있으면 resume 으로 연다.
    private func openSocket() async -> Bool {
        generation += 1
        let gen = generation
        let ws = urlSession.webSocketTask(with: wsURL)
        task = ws
        ws.resume()

        var open: [String: Any] = ["event": "open", "client_id": clientID]
        if let sid = sessionID, let token = resumeToken {
            open["resume"] = ["session_id": sid, "token": token]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: open),
              let text = String(data: data, encoding: .utf8) else { return false }
        do {
            try await ws.send(.string(text))
        } catch {
            trace("open 보내기 실패 \(error.localizedDescription)")
            if gen == generation { teardownSocket() }
            return false
        }

        // hello 를 8초 안에 받아야 붙은 것이다.
        let hello = await withTaskGroup(of: Bool.self) { group -> Bool in
            group.addTask { @MainActor in await self.awaitHello(ws, gen: gen) }
            group.addTask {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
        guard hello, gen == generation, !closedByUser else {
            if gen == generation {
                ws.cancel(with: .goingAway, reason: nil)
                teardownSocket()
            }
            return false
        }
        startReceiveLoop(ws, gen: gen)
        startPing(ws, gen: gen)
        return true
    }

    /// 첫 메시지들을 읽어 hello 를 기다린다. 거절(error)이면 false.
    private func awaitHello(_ ws: URLSessionWebSocketTask, gen: Int) async -> Bool {
        while gen == generation {
            guard let message = try? await ws.receive() else { return false }
            guard case let .string(text) = message,
                  let obj = Self.json(text), let event = obj["event"] as? String else { continue }
            if event == "hello" {
                sessionID = obj["session_id"] as? String
                resumeToken = obj["resume_token"] as? String
                audio.socket = ws
                isConnected = true
                state = "연결됨"
                reconnectAttempts = 0
                trace("hello \(sessionID ?? "-") resumed=\(obj["resumed"] as? Bool ?? false)")
                // 이어받기 직후 받아쓰기 구간이 열려 있었으면 다시 연다.
                if dictating { sendCtrl(Self.asrCtrlPayload(true, language: asrLanguage)) }
                return true
            }
            if event == "error" {
                // 4409: 이어받을 세션이 없다(유예가 지났다). 다음에는 새로 연다.
                if obj["code"] as? Int == 4409 {
                    sessionID = nil
                    resumeToken = nil
                }
                trace("거절 \(obj["code"] ?? "-") \(obj["message"] ?? "")")
                return false
            }
        }
        return false
    }

    private func startReceiveLoop(_ ws: URLSessionWebSocketTask, gen: Int) {
        Task { [weak self] in
            while true {
                let message: URLSessionWebSocketTask.Message
                do {
                    message = try await ws.receive()
                } catch {
                    await self?.lost(gen: gen, reason: error.localizedDescription)
                    return
                }
                guard let self else { return }
                switch message {
                case let .data(data):
                    self.audio.enqueue(data)
                case let .string(text):
                    await self.handle(text: text, gen: gen)
                @unknown default:
                    break
                }
            }
        }
    }

    private func handle(text: String, gen: Int) {
        guard gen == generation, let obj = Self.json(text), let event = obj["event"] as? String else { return }
        switch event {
        case "flushed":
            audio.dropPlayback()
        case "asr_error":
            onTranscriptError?(obj["message"] as? String ?? "음성을 글로 바꾸지 못했어요.")
        case "asr":
            onTranscript?(obj["text"] as? String ?? "", obj["final"] as? Bool ?? false, obj["review"] as? Bool ?? false)
        default:
            break
        }
    }

    /// ALB 는 60초, CloudFront 는 30초 동안 아무것도 오가지 않으면 끊는다. 침묵이 길어도 붙어 있게.
    private func startPing(_ ws: URLSessionWebSocketTask, gen: Int) {
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                guard let self, gen == self.generation else { return }
                ws.sendPing { _ in }
            }
        }
    }

    private func lost(gen: Int, reason: String) {
        guard gen == generation, !closedByUser else { return }
        trace("끊김 \(reason)")
        teardownSocket()
        state = "끊김"
        scheduleReconnect()
    }

    /// 1초 → 2초 → 4초, 상한 8초. 게이트웨이 유예가 60초라 그 안이면 같은 세션을 이어받는다.
    private func scheduleReconnect() {
        guard !closedByUser, reconnectTask == nil else { return }
        reconnectTask = Task { [weak self] in
            while let self, !self.closedByUser, !self.isConnected, !Task.isCancelled {
                self.reconnectAttempts += 1
                let delay = min(pow(2.0, Double(self.reconnectAttempts - 1)), 8.0)
                self.trace("재연결 \(self.reconnectAttempts)회차 — \(Int(delay))초 뒤")
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard !self.closedByUser, !Task.isCancelled else { break }
                if await self.openSocket() { break }
            }
            self?.reconnectTask = nil
        }
    }

    // MARK: - 화면이 부르는 것

    override func setMuted(_ muted: Bool) {
        audio.setMuted(muted)
    }

    override func beginListening() { audio.beginMonitoring() }

    override func endListening() { audio.endMonitoring() }

    override func setAsrLanguage(_ language: String?) {
        asrLanguage = language
    }

    override func setDictating(_ on: Bool) {
        dictating = on
        audio.setSending(on)
        sendCtrl(Self.asrCtrlPayload(on, language: asrLanguage))
    }

    private func sendCtrl(_ payload: [String: Any]) {
        guard let task, isConnected,
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8)
        else {
            trace("ctrl 못 보냄(연결 없음) — \(payload)")
            return
        }
        task.send(.string(text)) { _ in }
    }

    private static func json(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

/// WebSocket 회선의 오디오: 재생(AVAudioSourceNode + 짧은 재생 버퍼)과 마이크(입력 탭 → 24kHz 모노 s16).
///
/// 오디오 세션 규칙은 `CallAudioDevice` 와 같다(`.playAndRecord` + `.voiceChat`). 음성처리(에코 제거)
/// 는 같은 원격 설정(`call.voice_processing_enabled`)으로 켜고, 켜면 재생과 마이크를 한 엔진에 모은다 —
/// 음성처리 IO 의 에코 기준 신호가 자기 출력이라서다. 시뮬레이터에서는 끈다.
///
/// 재생 버퍼와 소켓은 오디오 스레드와 메인에서 함께 만지므로 `lock` 으로 감싼다.
final class WsCallAudio: @unchecked Sendable {
    static let wireRate: Double = 24_000
    /// 비었다가 다시 올 때 모아 두는 양(80ms). 짧으면 끊기고 길면 늦다.
    private static let prebufferSamples = 1_920
    /// 3초 넘게 쌓이면 오래된 것부터 버린다 — 늦은 소리는 소리가 아니다.
    private static let maxBufferedSamples = 72_000
    /// 비었다가 다시 올 때 이만큼(렌더 호출 수)만 기다렸다가 모인 만큼이라도 튼다. 짧은 발화가 묶이지 않게.
    private static let prebufferMaxWaitCalls = 8
    private static let loudThreshold = 300.0

    private let lock = OSAllocatedUnfairLock()
    private var samples: [Int16] = []
    private var readIndex = 0
    private var starved = true
    private var waitedCalls = 0
    private var muted = false
    private var sending = false
    private var _socket: URLSessionWebSocketTask?

    var socket: URLSessionWebSocketTask? {
        get { lock.withLock { _socket } }
        set { lock.withLock { _socket = newValue } }
    }

    private let engine = AVAudioEngine()
    private let separateCaptureEngine = AVAudioEngine()
    private var voiceProcessingActive = false
    private var captureEngine: AVAudioEngine { voiceProcessingActive ? engine : separateCaptureEngine }
    private var sourceNode: AVAudioSourceNode?
    private var playbackFormat: AVAudioFormat?
    private var configObserver: NSObjectProtocol?
    private var sessionConfigured = false
    private var monitoring = false
    private var tapInstalled = false
    private var converter: AVAudioConverter?
    private let wireFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: WsCallAudio.wireRate, channels: 1, interleaved: true
    )!

    // MARK: 세션

    private func configureSession() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setPreferredIOBufferDuration(0.02)
        try? session.setActive(true)
        if session.isInputGainSettable { try? session.setInputGain(1.0) }
        #if !targetEnvironment(simulator)
        if RemoteConfig.bool(CallAudioDevice.voiceProcessingConfigKey, fallback: false), !engine.isRunning {
            do {
                try engine.inputNode.setVoiceProcessingEnabled(true)
                if !engine.outputNode.isVoiceProcessingEnabled {
                    try engine.outputNode.setVoiceProcessingEnabled(true)
                }
                engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration =
                    AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
                voiceProcessingActive = true
            } catch {
                try? engine.inputNode.setVoiceProcessingEnabled(false)
                voiceProcessingActive = false
            }
        }
        #endif
    }

    // MARK: 재생

    func startPlayback() {
        configureSession()
        guard sourceNode == nil,
              let format = AVAudioFormat(standardFormatWithSampleRate: Self.wireRate, channels: 1)
        else { return }
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, list in
            self?.render(frameCount: Int(frameCount), list: list)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        sourceNode = node
        playbackFormat = format
        observeConfigurationChange()
        if !engine.isRunning {
            engine.prepare()
            try? engine.start()
        }
    }

    /// **실시간 오디오 스레드.** 버퍼에서 꺼내 float 로 쓴다. 할당 없음.
    private func render(frameCount: Int, list: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return }
        var sum = 0.0
        var n = 0
        var wrote = 0
        lock.withLock {
            let available = samples.count - readIndex
            if starved {
                waitedCalls += 1
                if available >= Self.prebufferSamples || (available > 0 && waitedCalls >= Self.prebufferMaxWaitCalls) {
                    starved = false
                }
            }
            if !starved && !muted {
                wrote = min(frameCount, available)
                for i in 0..<wrote {
                    let v = samples[readIndex + i]
                    out[i] = Float(v) / 32768.0
                    if i % 16 == 0 {
                        let d = Double(v)
                        sum += d * d
                        n += 1
                    }
                }
                readIndex += wrote
                if readIndex >= 24_000 {
                    samples.removeFirst(readIndex)
                    readIndex = 0
                }
                if wrote < frameCount {
                    starved = true
                    waitedCalls = 0
                }
            }
        }
        if wrote < frameCount {
            for i in wrote..<frameCount { out[i] = 0 }
        }
        guard n > 0 else { return }
        let rms = (sum / Double(n)).squareRoot()
        if rms > Self.loudThreshold { SpeechActivity.shared.noteLoud() }
        SpeechActivity.shared.noteRender(rms: rms)
    }

    func enqueue(_ data: Data) {
        let count = data.count / 2
        guard count > 0 else { return }
        lock.withLock {
            if muted { return }
            data.withUnsafeBytes { raw in
                let src = raw.bindMemory(to: Int16.self)
                samples.append(contentsOf: src.prefix(count).map { Int16(littleEndian: $0) })
            }
            let buffered = samples.count - readIndex
            if buffered > Self.maxBufferedSamples {
                readIndex += buffered - Self.maxBufferedSamples
            }
        }
    }

    /// 끼어들기·음소거: 쌓인 소리를 버린다.
    func dropPlayback() {
        lock.withLock {
            samples.removeAll(keepingCapacity: true)
            readIndex = 0
            starved = true
            waitedCalls = 0
        }
    }

    func setMuted(_ on: Bool) {
        lock.withLock { muted = on }
        if on {
            dropPlayback()
            SpeechActivity.shared.noteRender(rms: 0)
        }
    }

    /// 립싱크 AVPlayer 등이 세션에 끼어들면 엔진이 구성 변경으로 멈추고 스스로 안 켜진다. 다시 잇고 켠다.
    private func observeConfigurationChange() {
        guard configObserver == nil else { return }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if let node = self.sourceNode, let format = self.playbackFormat {
                self.engine.connect(node, to: self.engine.mainMixerNode, format: format)
            }
            if !self.engine.isRunning {
                self.engine.prepare()
                try? self.engine.start()
            }
        }
    }

    // MARK: 마이크

    func setSending(_ on: Bool) {
        lock.withLock { sending = on }
    }

    /// 통화 내내 마이크를 듣는다. 크기는 늘 재고(VoiceGate), 게이트웨이로는 받아쓰기 구간에만 보낸다.
    func beginMonitoring() {
        guard !monitoring else { return }
        configureSession()
        let input = captureEngine.inputNode
        let native = input.outputFormat(forBus: 0)
        guard native.sampleRate > 0, native.channelCount > 0 else { return }
        converter = AVAudioConverter(from: native, to: wireFormat)
        if !tapInstalled {
            input.installTap(onBus: 0, bufferSize: 1024, format: native) { [weak self] buffer, _ in
                self?.deliver(buffer)
            }
            tapInstalled = true
        }
        if !captureEngine.isRunning {
            captureEngine.prepare()
            do { try captureEngine.start() } catch { return }
        }
        monitoring = true
    }

    func endMonitoring() {
        guard monitoring else { return }
        monitoring = false
        if tapInstalled {
            captureEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if !voiceProcessingActive, separateCaptureEngine.isRunning { separateCaptureEngine.stop() }
        converter = nil
    }

    /// **실시간 오디오 스레드.** 크기를 재고, 받아쓰기 구간이면 24kHz 모노로 바꿔 보낸다.
    private func deliver(_ buffer: AVAudioPCMBuffer) {
        Self.noteInputLevel(buffer)
        let (isSending, ws) = lock.withLock { (sending, _socket) }
        guard isSending, let ws, let converter, buffer.frameLength > 0 else { return }
        let ratio = Self.wireRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: wireFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0, let ch = out.int16ChannelData?[0] else { return }
        let data = Data(bytes: ch, count: Int(out.frameLength) * 2)
        ws.send(.data(data)) { _ in }
    }

    private static func noteInputLevel(_ buffer: AVAudioPCMBuffer) {
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        var sum = 0.0
        var n = 0
        if let f = buffer.floatChannelData?[0] {
            var i = 0
            while i < count {
                let v = Double(f[i]) * 32767.0
                sum += v * v
                n += 1
                i += 16
            }
        } else if let s16 = buffer.int16ChannelData?[0] {
            var i = 0
            while i < count {
                let v = Double(s16[i])
                sum += v * v
                n += 1
                i += 16
            }
        }
        guard n > 0 else { return }
        MicActivity.shared.note(rms: (sum / Double(n)).squareRoot())
    }

    func stopAll() {
        endMonitoring()
        dropPlayback()
        if let node = sourceNode {
            engine.disconnectNodeOutput(node)
            engine.detach(node)
            sourceNode = nil
        }
        if engine.isRunning { engine.stop() }
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        socket = nil
        setSending(false)
    }
}
