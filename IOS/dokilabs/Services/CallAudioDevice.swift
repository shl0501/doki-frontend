import AVFoundation
import Foundation
import WebRTC

/// 통화가 쓰는 WebRTC 오디오 장치. 캐릭터 목소리를 내보내고, 마이크를 실어 보낸다.
///
/// **왜 직접 만드는가** — WebRTC 의 기본 오디오 장치는 `AUVoiceIO`(음성처리 유닛)를
/// 쓴다. 시뮬레이터에는 오디오 하드웨어가 없어 그 유닛 초기화가 타임아웃 나고 앱이
/// abort 한다. 그래서 `AVAudioEngine` 으로 직접 짠 장치를 끼운다.
///
/// **원래는 재생만 했다.** 사용자 발화가 텍스트로만 오던 시절에는 녹음 쪽을 통째로
/// 비워 두고 성공만 답했다(`startRecording { true }`). 받아쓰기가 들어오면서 그것이
/// 정확한 고장 원인이 되었다 — 협상이 `sendrecv` 로 끝나고 트랙을 붙여도 **샘플을
/// 넘겨주는 곳이 없어** 게이트웨이에는 무음만 도착했다. 여기서 녹음을 채운다.
///
/// **이 장치가 오디오 세션을 단독으로 소유한다.** 예전에는 여기서 `.playback` 을,
/// `RtcVoiceSession` 에서 `.playAndRecord` 를 각각 걸어 나중에 부른 쪽이 이겼다.
/// 재생 초기화가 뒤에 오면 입력 경로가 사라진다. 세션을 만지는 곳을 하나로 모은다.
final class CallAudioDevice: NSObject, RTCAudioDevice {
    /// WebRTC 가 원하는 형식. 48kHz 스테레오가 이 스택의 기본 송출 포맷이다.
    private static let sampleRate: Double = 48_000
    private static let channels: AVAudioChannelCount = 2
    /// 마이크는 모노로 올린다. 받아쓰기는 채널을 하나만 쓴다.
    private static let inputChannels: AVAudioChannelCount = 1
    private static let bufferDuration: TimeInterval = 0.02  // 20ms

    private let engine = AVAudioEngine()
    /// **녹음은 엔진을 따로 쓴다.** 재생 엔진에 입력 탭을 얹으면 시뮬레이터에서
    /// IO 유닛이 그 자리에서 무너진다("iounit stopped unexpectedly > pausing the
    /// engine"). 재생이 살아 있는 채로 마이크만 여닫으려면 분리해야 한다.
    ///
    /// 단, 음성처리(에코 제거)를 켠 경우는 예외다 — 아래 `voiceProcessingActive`.
    private let separateCaptureEngine = AVAudioEngine()
    /// 마이크 탭이 걸리는 엔진. 음성처리를 켜면 재생 엔진과 **같은 엔진**이다.
    private var captureEngine: AVAudioEngine {
        voiceProcessingActive ? engine : separateCaptureEngine
    }

    // MARK: - 에코 제거(음성처리)

    /// 음성처리 IO 를 켤지 정하는 운영 설정. 기본은 꺼 둔다.
    ///
    /// **지금 이 장치에는 에코 제거가 없다.** 세션을 `.voiceChat` 으로 잡아도
    /// `AVAudioEngine` 의 IO 노드는 평범한 RemoteIO 로 돈다 — 에코 제거는 음성처리 IO
    /// (VPIO) 유닛이 하는 일이고, 엔진에서는 `setVoiceProcessingEnabled(true)` 를 불러야만
    /// 그 유닛으로 바뀐다. WebRTC 의 소프트웨어 AEC 도 iOS 빌드에서는 "VPIO 가 하니까"
    /// 꺼져 있어서, 이 사용자 정의 ADM 경로에서는 어느 쪽도 에코를 지우지 않는다.
    /// 캐릭터 목소리가 마이크로 되들어오는 것은 지금 VoiceGate 의 '말하는 중 문턱'
    /// (`open_level_speaking`)으로만 막고 있다.
    ///
    /// VPIO 의 에코 기준 신호는 **자기 출력**이다. 재생을 다른 엔진으로 내보내면 지울
    /// 기준이 없으므로, 켤 때는 재생과 마이크를 한 엔진(`engine`)에 모은다. 엔진을 나눈
    /// 이유(시뮬레이터에서 IO 유닛이 무너짐)는 시뮬레이터 이야기라, 시뮬레이터에서는
    /// 켜지 않는다. 실기기 검증 전이라 원격 설정으로만 켠다.
    static let voiceProcessingConfigKey = "call.voice_processing_enabled"

    /// 이번 프로세스에서 음성처리를 쓰는가. 첫 세션 설정 때 한 번 정하고 바꾸지 않는다 —
    /// 통화 도중 엔진 구성이 바뀌면 탭·노드 연결이 엇갈린다.
    private var voiceProcessingActive = false
    private var voiceProcessingResolved = false

    /// 시뮬레이터면 설정과 무관하게 끈다. 음성처리 유닛 초기화가 거기서 abort 한다.
    static func wantsVoiceProcessing(
        configEnabled: Bool, isSimulator: Bool
    ) -> Bool {
        configEnabled && !isSimulator
    }

    private static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    /// 엔진이 서기 **전에** 불러야 한다. 돌아가는 엔진에서는 켤 수 없다.
    private func resolveVoiceProcessingIfNeeded() {
        guard !voiceProcessingResolved else { return }
        voiceProcessingResolved = true
        let wanted = Self.wantsVoiceProcessing(
            configEnabled: RemoteConfig.bool(Self.voiceProcessingConfigKey, fallback: false),
            isSimulator: Self.isSimulator
        )
        guard wanted, !engine.isRunning else { return }
        do {
            // 입력 노드에 켜면 같은 엔진의 출력 노드도 함께 음성처리 IO 로 바뀐다
            // (둘은 한 유닛이다). 출력 쪽에도 명시해 두어 어느 순서로 불려도 같게 한다.
            try engine.inputNode.setVoiceProcessingEnabled(true)
            if !engine.outputNode.isVoiceProcessingEnabled {
                try engine.outputNode.setVoiceProcessingEnabled(true)
            }
            // VPIO 는 기본으로 다른 앱·플레이어 소리를 크게 줄인다(ducking). 립싱크 영상 등
            // 우리 쪽 다른 소리가 함께 죽지 않게 가장 약하게 둔다.
            engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration =
                AVAudioVoiceProcessingOtherAudioDuckingConfiguration(
                    enableAdvancedDucking: false, duckingLevel: .min
                )
            voiceProcessingActive = true
            let format = engine.inputNode.outputFormat(forBus: 0)
            NSLog("[mic] 음성처리(에코 제거) 켬 %.0fHz ch=%u", format.sampleRate, format.channelCount)
        } catch {
            // 못 켜면 예전 구성(엔진 둘, 에코 제거 없음)으로 돈다.
            try? engine.inputNode.setVoiceProcessingEnabled(false)
            voiceProcessingActive = false
            NSLog("[mic] 음성처리 켜기 실패 — 예전 구성으로 %@", error.localizedDescription)
        }
    }

    /// 캡처 엔진을 세운다. 음성처리 중이면 그 엔진이 재생 엔진이기도 하므로, 재생이
    /// 살아 있는 동안은 세우지 않는다 — 마이크를 닫다가 캐릭터 목소리가 끊긴다.
    private func stopCaptureEngineIfUnused() {
        if voiceProcessingActive {
            guard !playoutInitialized else { return }
        }
        if captureEngine.isRunning { captureEngine.stop() }
    }
    private var sourceNode: AVAudioSourceNode?
    private weak var delegate: RTCAudioDeviceDelegate?

    private var renderFormat: AVAudioFormat?
    private var configObserver: NSObjectProtocol?

    private var initialized = false
    private var playoutInitialized = false
    private var playing = false

    private var captureFormat: AVAudioFormat?
    private var converter: AVAudioConverter?
    /// 캡처 엔진과 입력 탭은 메인(VAD), WebRTC worker, 설정 변경 콜백에서 만진다.
    /// AVAudioEngine 은 같은 bus 의 탭을 동시에 교체하면 NSException 으로 abort 하므로
    /// 설치·제거·시작·종료를 반드시 이 락 안에서 직렬화한다.
    private let captureLifecycleLock = NSRecursiveLock()
    private var captureTapInstalled = false
    private var recordingInitialized = false
    private var recording = false
    /// 통화 내내 마이크를 **듣기만** 하는 중인가.
    ///
    /// WebRTC 는 실제로 보낼 때가 되어야 녹음을 시작한다. 그런데 받아쓰기 구간을
    /// 여는 판단(VoiceGate)은 그 전에 소리를 들어야 한다 — 문이 열려야 소리가 오고
    /// 소리가 와야 문이 열리는 교착이 된다. 그래서 통화가 서면 캡처를 먼저 돌리고,
    /// `recording` 은 **WebRTC 로 넘길지**만 가른다.
    private var monitoring = false
    /// 넘겨준 샘플 수. ADM 에 줄 타임스탬프를 이걸로 만든다 — 탭이 주는 시각은
    /// 변환 전 형식 기준이라 그대로 쓰면 48kHz 기준과 어긋난다.
    private var capturedFrames: Int64 = 0
    /// 탭이 실제로 불리는지 세는 값. 로그로만 쓴다.
    private var tapCalls = 0

    // MARK: - 형식

    var deviceInputSampleRate: Double { Self.sampleRate }
    var inputIOBufferDuration: TimeInterval { Self.bufferDuration }
    /// **0 이면 native ADM 이 녹음 경로를 만들지 않는다.** 재생만 하던 시절의 값이
    /// 여기 남아 있어서, 트랙을 붙여도 마이크가 영영 흐르지 않았다.
    var inputNumberOfChannels: Int { Int(Self.inputChannels) }
    var inputLatency: TimeInterval { 0 }

    var deviceOutputSampleRate: Double { Self.sampleRate }
    var outputIOBufferDuration: TimeInterval { Self.bufferDuration }
    var outputNumberOfChannels: Int { Int(Self.channels) }
    var outputLatency: TimeInterval { 0 }

    // MARK: - 수명주기

    var isInitialized: Bool { initialized }

    func initialize(with delegate: RTCAudioDeviceDelegate) -> Bool {
        self.delegate = delegate
        // **엔진이 뜨기 전에 잡는다.** 돌아가는 엔진 밑에서 카테고리를 갈면
        // 라우트가 바뀌면서 IO 유닛이 멈추고, 재생까지 같이 죽는다.
        configureSession()
        initialized = true
        return true
    }

    func terminateDevice() -> Bool {
        _ = stopRecording()
        _ = stopPlayout()
        delegate = nil
        initialized = false
        return true
    }

    // MARK: - 오디오 세션

    /// 재생과 녹음이 함께 쓰는 단 하나의 세션 설정.
    ///
    /// `.playAndRecord` 여야 입력 경로가 생긴다. `.voiceChat` 은 음성용 라우팅·EQ 를
    /// 고른다. **이 모드만으로는 에코 제거가 켜지지 않는다** — `AVAudioEngine` 은
    /// 음성처리 IO 를 직접 켜야 한다(`resolveVoiceProcessingIfNeeded`). 꺼져 있으면
    /// 스피커로 나간 캐릭터 목소리를 마이크가 도로 주울 수 있다.
    private var sessionConfigured = false

    private func configureSession() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(
            .playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth]
        )
        try? session.setPreferredIOBufferDuration(Self.bufferDuration)
        try? session.setActive(true)
        // 기기/시뮬레이터가 허용하는 경우 입력 게인을 최대로 둔다.
        // 실제 하드웨어가 고정 게인을 쓰면 아무 변화가 없고, 그 경우에도 안전하게 무시된다.
        if session.isInputGainSettable {
            try? session.setInputGain(1.0)
        }
        // 세션이 선 뒤, 어느 엔진도 돌기 전이다. 음성처리는 여기서만 켤 수 있다.
        resolveVoiceProcessingIfNeeded()
    }

    /// 재생·녹음 중 하나라도 살아 있으면 엔진이 돌아야 한다.
    private func startEngineIfNeeded() -> Bool {
        if engine.isRunning { return true }
        do {
            engine.prepare()
            try engine.start()
            return true
        } catch {
            return false
        }
    }

    // MARK: - 재생

    var isPlayoutInitialized: Bool { playoutInitialized }

    func initializePlayout() -> Bool {
        guard initialized, !playoutInitialized else { return playoutInitialized }

        configureSession()

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Self.sampleRate,
            channels: Self.channels,
            interleaved: true
        ) else { return false }

        // 블록 인자 순서는 헤더가 정본이다:
        //   (actionFlags, timestamp, inputBusNumber, frameCount, outputData)
        let node = AVAudioSourceNode(format: format) { [weak self] _, timestamp, frameCount, audioBufferList in
            guard let self, let delegate = self.delegate else { return noErr }
            var flags = AudioUnitRenderActionFlags()
            // WebRTC 가 이 버퍼를 채운다. 받을 소리가 없으면 무음이 남는다.
            let status = delegate.getPlayoutData(&flags, timestamp, 0, frameCount, audioBufferList)
            // 방금 채워진 게 20ms 뒤 스피커로 나갈 파형이다. 입을 여기에 맞춘다.
            if status == noErr, !flags.contains(.unitRenderAction_OutputIsSilence) {
                Self.noteLevel(audioBufferList)
            }
            return status
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        sourceNode = node
        renderFormat = format
        observeConfigurationChange()
        playoutInitialized = true
        return true
    }

    /// 엔진이 스스로 멈추는 경우에 대비한다.
    ///
    /// 다른 오디오 객체가 세션에 끼어들면(우리 경우 립싱크 AVPlayer 가 뜰 때)
    /// `AVAudioEngine` 은 **구성 변경**으로 정지하고 스스로 다시 켜지지 않는다.
    /// 그러면 렌더 콜백이 끊겨 WebRTC 로 오던 소리가 통째로 사라진다.
    /// 실제로 그랬다 — 립싱크를 켜자 음성이 안 들렸다.
    private func observeConfigurationChange() {
        guard configObserver == nil else { return }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            self?.restartEngine()
        }
    }

    private func restartEngine() {
        guard playoutInitialized || recordingInitialized
                || (voiceProcessingActive && monitoring) else { return }
        // 구성이 바뀌면 연결이 끊긴다. 다시 잇고 켠다.
        if let node = sourceNode, let format = renderFormat {
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        // `engine` 은 재생 전용이고 입력 탭은 별도 `captureEngine` 에 있다. 재생 엔진의
        // 구성 변경 때 캡처 탭을 다시 걸면 WebRTC worker 의 녹음 초기화와 경합해
        // `InstallTapOnNode` 가 NSException 으로 앱을 abort 한다. 캡처 수명주기는 아래
        // 전용 락과 단일 탭 상태가 관리한다.
        guard !engine.isRunning else { return }
        _ = startEngineIfNeeded()
    }

    var isPlaying: Bool { playing }

    func startPlayout() -> Bool {
        guard playoutInitialized, !playing else { return playing }
        guard startEngineIfNeeded() else { return false }
        playing = true
        return true
    }

    func stopPlayout() -> Bool {
        guard playing || playoutInitialized else { return true }
        playing = false
        playoutInitialized = false
        if let sourceNode {
            engine.disconnectNodeOutput(sourceNode)
            engine.detach(sourceNode)
            self.sourceNode = nil
        }
        teardownEngineIfIdle()
        return true
    }

    // MARK: - 녹음

    var isRecordingInitialized: Bool { recordingInitialized }

    func initializeRecording() -> Bool {
        captureLifecycleLock.lock()
        defer { captureLifecycleLock.unlock() }
        guard initialized, !recordingInitialized else { return recordingInitialized }

        configureSession()

        // 탭이 주는 형식은 기기가 정한다(시뮬레이터·기기·블루투스가 다 다르다).
        // 그것을 WebRTC 가 원하는 48kHz 모노 s16 으로 변환해서 넘긴다.
        let native = captureEngine.inputNode.outputFormat(forBus: 0)
        NSLog("[mic] initializeRecording native=%.0fHz ch=%u", native.sampleRate, native.channelCount)
        guard native.sampleRate > 0, native.channelCount > 0 else {
            NSLog("[mic] 입력 형식이 비어 있다 — 녹음 경로를 못 만든다")
            return false
        }
        guard let target = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Self.sampleRate,
            channels: Self.inputChannels,
            interleaved: true
        ), let converter = AVAudioConverter(from: native, to: target) else {
            NSLog("[mic] 변환기 생성 실패")
            return false
        }

        captureFormat = target
        self.converter = converter
        capturedFrames = 0
        installCaptureTap()
        observeConfigurationChange()
        recordingInitialized = true
        NSLog("[mic] 녹음 준비 완료")
        return true
    }

    private func installCaptureTap() {
        // 호출자는 `captureLifecycleLock` 을 잡고 있다. VAD 감시와 WebRTC 녹음은 같은
        // 탭을 공유한다. 이미 설치됐다면 실행 중인 탭을 제거·재설치하지 않는다.
        guard !captureTapInstalled else { return }
        let input = captureEngine.inputNode
        let native = input.outputFormat(forBus: 0)
        guard native.sampleRate > 0 else { return }
        input.installTap(onBus: 0, bufferSize: 1024, format: native) { [weak self] buffer, _ in
            self?.deliver(buffer)
        }
        captureTapInstalled = true
        NSLog("[mic] 입력 탭 설치 %.0fHz", native.sampleRate)
    }

    /// 설치한 탭이 있을 때만 제거한다. `removeTap` 자체를 중복 호출하는 경합도 막는다.
    private func removeCaptureTap() {
        guard captureTapInstalled else { return }
        captureEngine.inputNode.removeTap(onBus: 0)
        captureTapInstalled = false
    }

    // MARK: - 듣기만 하는 경로

    /// 통화가 서면 부른다. 탭을 걸고 캡처 엔진을 돌린다 — 보내지는 않는다.
    func beginMonitoring() {
        captureLifecycleLock.lock()
        defer { captureLifecycleLock.unlock() }
        guard !monitoring else { return }
        configureSession()
        installCaptureTap()
        if !captureEngine.isRunning {
            captureEngine.prepare()
            do {
                try captureEngine.start()
            } catch {
                NSLog("[mic] 감시 시작 실패 %@", error.localizedDescription)
                return
            }
        }
        monitoring = true
        // 음성처리 중이면 이 엔진이 곧 재생 엔진이다. 구성 변경으로 멈추면 다시 켜야 한다.
        if voiceProcessingActive { observeConfigurationChange() }
        NSLog("[mic] 감시 시작 — 듣기만 한다")
    }

    /// 통화가 끝나면 부른다. WebRTC 가 아직 녹음 중이면 엔진은 두고 표시만 내린다.
    func endMonitoring() {
        captureLifecycleLock.lock()
        defer { captureLifecycleLock.unlock() }
        guard monitoring else { return }
        monitoring = false
        guard !recording, !recordingInitialized else { return }
        removeCaptureTap()
        stopCaptureEngineIfUnused()
        teardownEngineIfIdle()
        NSLog("[mic] 감시 끝")
    }

    var isRecording: Bool { recording }

    func startRecording() -> Bool {
        captureLifecycleLock.lock()
        defer { captureLifecycleLock.unlock() }
        guard recordingInitialized, !recording else { return recording }
        if !captureEngine.isRunning {
            do {
                captureEngine.prepare()
                try captureEngine.start()
            } catch {
                NSLog("[mic] 캡처 엔진 시작 실패 %@", error.localizedDescription)
                return false
            }
        }
        recording = true
        NSLog("[mic] startRecording")
        return true
    }

    func stopRecording() -> Bool {
        captureLifecycleLock.lock()
        defer { captureLifecycleLock.unlock() }
        guard recording || recordingInitialized else { return true }
        recording = false
        recordingInitialized = false
        converter = nil
        captureFormat = nil
        // 듣기만 하는 중이면 탭과 엔진은 그대로 둔다. 여기서 걷으면 다음 발화를
        // 감지할 귀가 사라져 받아쓰기가 한 번 돌고 영영 멈춘다.
        guard !monitoring else { return true }
        removeCaptureTap()
        stopCaptureEngineIfUnused()
        teardownEngineIfIdle()
        return true
    }

    /// 재생도 녹음도 끝났을 때만 엔진과 관찰자를 정리한다.
    private func teardownEngineIfIdle() {
        guard !playoutInitialized, !recordingInitialized else { return }
        // 음성처리 중이면 마이크 감시도 같은 엔진 위에 있다. 재생만 끝났다고 세우면 귀가 닫힌다.
        if voiceProcessingActive, monitoring { return }
        if engine.isRunning { engine.stop() }
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
    }

    /// 마이크 한 조각을 WebRTC 로 넘긴다. **실시간 오디오 스레드에서 돈다.**
    private func deliver(_ buffer: AVAudioPCMBuffer) {
        tapCalls += 1
        if tapCalls % 50 == 1 {
            NSLog("[mic] 탭 %d회 frames=%u recording=%d", tapCalls, buffer.frameLength, recording ? 1 : 0)
        }

        // **크기는 `recording` 과 무관하게 잰다.** 받아쓰기 구간을 여는 판단(VoiceGate)이
        // 이 값을 보는데, 구간이 열려야만 잰다면 영원히 안 열린다 — 닭이 먼저인 문제다.
        // WebRTC 로 넘기는 것만 아래 guard 가 막는다.
        Self.noteInputLevel(buffer)

        guard recording,
              let delegate,
              let converter,
              let target = captureFormat,
              buffer.frameLength > 0
        else { return }

        // 변환 후 길이는 샘플레이트 비율로 늘거나 준다. 여유를 조금 더 잡는다 —
        // 모자라면 변환기가 남은 입력을 물고 있다가 다음 조각에서 어긋난다.
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }

        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            // 이 조각 하나만 준다. 두 번째 호출에 또 주면 같은 소리가 겹친다.
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0 else {
            NSLog("[mic] 변환 실패 %@", error?.localizedDescription ?? "빈 결과")
            return
        }

        var flags = AudioUnitRenderActionFlags()
        var stamp = AudioTimeStamp()
        stamp.mSampleTime = Float64(capturedFrames)
        stamp.mFlags = .sampleTimeValid
        capturedFrames += Int64(out.frameLength)

        // `inputData` 를 채워 주면 `renderBlock` 은 필요 없다 — 헤더가 둘 중 하나면
        // 된다고 적어 두었다. 우리는 탭에서 이미 받은 샘플을 들고 있다.
        _ = delegate.deliverRecordedData(
            &flags, &stamp, 0, out.frameLength, out.audioBufferList, nil, nil
        )
    }

    // MARK: - 음량 측정

    /// 무음과 말소리를 가르는 선(int16 RMS).
    ///
    /// 무음 바닥은 컴포트 노이즈를 넣어도 100 밑이고 말소리는 2000~8000 언저리다.
    /// 그 사이 넉넉한 곳에 둔다.
    private static let loudThreshold = 300.0

    /// 마이크 버퍼의 크기를 재서 `MicActivity` 에 남긴다.
    ///
    /// **실시간 오디오 스레드에서 돈다.** 할당·락 금지 — 포인터 산술과 곱셈뿐이다.
    ///
    /// 탭이 주는 형식은 기기가 정한다(보통 float32 비인터리브). 재생 쪽 `noteLevel` 은
    /// 변환이 끝난 int16 을 보지만 여기는 원본을 보므로, 어느 쪽이 와도 같은
    /// **int16 눈금**으로 맞춰 내보낸다 — 문턱 상수를 한 벌만 쓰기 위해서다.
    private static func noteInputLevel(_ buffer: AVAudioPCMBuffer) {
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }

        // 전부 볼 필요 없다. 16개마다 하나면 크기는 충분히 나온다.
        var sum = 0.0
        var n = 0
        if let f = buffer.floatChannelData?[0] {
            var i = 0
            while i < count {
                let v = Double(f[i]) * 32767.0   // int16 눈금으로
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

    /// 재생 직전 버퍼의 크기를 재고, 소리가 나면 표시만 남긴다.
    ///
    /// **실시간 오디오 스레드에서 돈다.** 할당·락·객체 생성 금지. 여기서 하는 일은
    /// 포인터 산술과 곱셈뿐이다.
    private static func noteLevel(_ list: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        guard let raw = buffers.first?.mData else { return }
        let count = Int(buffers[0].mDataByteSize) / MemoryLayout<Int16>.size
        guard count > 0 else { return }
        let samples = raw.assumingMemoryBound(to: Int16.self)

        // 전부 볼 필요 없다. 20ms 안에서 16개마다 하나씩 봐도 크기는 충분히 나온다.
        var sum = 0.0
        var n = 0
        var i = 0
        while i < count {
            let v = Double(samples[i])
            sum += v * v
            n += 1
            i += 16
        }
        guard n > 0 else { return }
        let rms = (sum / Double(n)).squareRoot()
        if rms > loudThreshold {
            SpeechActivity.shared.noteLoud()
        }
        SpeechActivity.shared.noteRender(rms: rms)
    }
}
