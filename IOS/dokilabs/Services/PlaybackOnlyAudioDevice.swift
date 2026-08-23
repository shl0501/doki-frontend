import AVFoundation
import Foundation
import WebRTC

/// 마이크를 열지 않는 WebRTC 오디오 장치. 받은 소리를 재생만 한다.
///
/// WebRTC 의 기본 오디오 장치는 `AUVoiceIO`(음성처리 유닛)를 쓴다. 전화통화용이라
/// 에코 제거·잡음 억제를 하는데, 그러려면 **마이크와 스피커를 한 덩어리로 잡는다.**
/// 문제가 둘이었다.
///
/// - 시뮬레이터에는 오디오 하드웨어가 없어 그 유닛 초기화가 타임아웃 나고 앱이 abort 한다.
/// - 실기기에서는 마이크 권한을 요구한다 — 쓰지도 않는데.
///
/// 우리 통화는 **받기만 한다.** 사용자 발화는 텍스트로 오지 목소리로 오지 않는다.
/// 그래서 녹음 쪽을 통째로 없애고 재생만 하는 장치를 끼운다. 마이크 권한이 필요 없고
/// 시뮬레이터에서도 돈다.
///
/// 재생은 `AVAudioEngine` 의 소스 노드로 한다 — WebRTC 가 `getPlayoutData` 로 채워
/// 주는 버퍼를 그대로 출력에 흘린다.
final class PlaybackOnlyAudioDevice: NSObject, RTCAudioDevice {
    /// WebRTC 가 원하는 형식. 48kHz 스테레오가 이 스택의 기본 송출 포맷이다.
    private static let sampleRate: Double = 48_000
    private static let channels: AVAudioChannelCount = 2
    private static let bufferDuration: TimeInterval = 0.02  // 20ms

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private weak var delegate: RTCAudioDeviceDelegate?

    private var renderFormat: AVAudioFormat?
    private var configObserver: NSObjectProtocol?

    private var initialized = false
    private var playoutInitialized = false
    private var playing = false

    // MARK: - 형식

    var deviceInputSampleRate: Double { Self.sampleRate }
    var inputIOBufferDuration: TimeInterval { Self.bufferDuration }
    // 0 이면 native ADM 이 녹음 경로를 만들지 않는다.
    var inputNumberOfChannels: Int { 0 }
    var inputLatency: TimeInterval { 0 }

    var deviceOutputSampleRate: Double { Self.sampleRate }
    var outputIOBufferDuration: TimeInterval { Self.bufferDuration }
    var outputNumberOfChannels: Int { Int(Self.channels) }
    var outputLatency: TimeInterval { 0 }

    // MARK: - 수명주기

    var isInitialized: Bool { initialized }

    func initialize(with delegate: RTCAudioDeviceDelegate) -> Bool {
        self.delegate = delegate
        initialized = true
        return true
    }

    func terminateDevice() -> Bool {
        stopPlayout()
        delegate = nil
        initialized = false
        return true
    }

    // MARK: - 재생

    var isPlayoutInitialized: Bool { playoutInitialized }

    func initializePlayout() -> Bool {
        guard initialized, !playoutInitialized else { return playoutInitialized }

        // 받기만 하므로 .playback 이다. .playAndRecord 로 두면 마이크가 딸려 온다.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)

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
        guard playoutInitialized, let node = sourceNode, let format = renderFormat else { return }
        // 구성이 바뀌면 연결이 끊긴다. 다시 잇고 켠다.
        engine.connect(node, to: engine.mainMixerNode, format: format)
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    var isPlaying: Bool { playing }

    func startPlayout() -> Bool {
        guard playoutInitialized, !playing else { return playing }
        do {
            try engine.start()
            playing = true
            return true
        } catch {
            return false
        }
    }

    func stopPlayout() -> Bool {
        guard playing else { return true }
        engine.stop()
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        if let sourceNode {
            engine.detach(sourceNode)
            self.sourceNode = nil
        }
        playing = false
        playoutInitialized = false
        return true
    }


    // MARK: - 음량 측정

    /// 무음과 말소리를 가르는 선(int16 RMS).
    ///
    /// 무음 바닥은 컴포트 노이즈를 넣어도 100 밑이고 말소리는 2000~8000 언저리다.
    /// 그 사이 넉넉한 곳에 둔다.
    private static let loudThreshold = 300.0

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

    // MARK: - 녹음 (하지 않는다)
    //
    // 전부 성공을 답하되 아무것도 하지 않는다. 실패를 답하면 native ADM 이 장치를
    // 통째로 못 쓴다고 판단해 재생까지 멈춘다.

    var isRecordingInitialized: Bool { false }
    func initializeRecording() -> Bool { true }
    var isRecording: Bool { false }
    func startRecording() -> Bool { true }
    func stopRecording() -> Bool { true }
}
