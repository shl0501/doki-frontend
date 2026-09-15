import AVFoundation
import Combine
import Foundation
import Synchronization

/// 항상 열려 있는 음성 입력.
///
/// 버튼을 눌러 녹음을 시작하는 방식이 아니다 — 통화가 열리면 마이크는 계속 듣고,
/// 말이 시작되면 담고, **조용해진 지 `silenceToFinalize` 가 지나면** 그 한 마디를
/// 닫아 콜백으로 넘긴다. 마이크 버튼은 이 흐름 전체를 껐다 켜는 음소거다.
///
/// ## 스레드 모델
///
/// 판정·변환·파일 쓰기 전부 **탭 콜백 스레드에서 그대로** 한다. `installTap` 콜백은
/// 실시간 렌더 스레드가 아니라 전용 큐라 할당·IO 가 허용되고, 콜백은 직렬로 오므로
/// 내부 상태에 락이 필요 없다. 밖(메인)과 오가는 것은 원자 플래그 둘(`mutedFlag`·
/// `stopRequested`)과, UI 미러링·완성 콜백을 메인으로 던지는 것뿐이다.
/// `SpeechActivity` 가 같은 규율로 이미 검증한 모델이다.
///
/// ## 판정이 비대칭인 이유
///
/// 여는 건 즉시, 닫는 건 기다린다. 말에는 단어 사이 빈틈이 있어서 대칭으로 하면
/// 문장 하나가 여러 토막으로 잘린다.
///
/// ## 캐릭터가 말하는 동안
///
/// 스피커로 나가는 캐릭터 목소리가 마이크로 되돌아온다. 에코 제거는 오디오 세션의
/// `.voiceChat` 모드(AEC)가 맡고, 여기서는 **여는 문턱만 올린다** — 잔향에 문이
/// 열리면 캐릭터의 말이 사용자 발화로 둔갑해 전송된다. 이미 담는 중이면 문턱을
/// 올리지 않는다: 끼어들기(barge-in)는 살아 있어야 한다.
///
/// ## 산출물
///
/// 16kHz 모노 WAV. 전사 API가 받는 형식 중 궁합이 가장 단순하고, 1초 32KB 라
/// 서버 용량 상한에도 여유가 크다.
final class VoiceInput: ObservableObject, @unchecked Sendable {

    /// 지금 한 마디를 담는 중인가. "말하는 중" 배지가 본다. 메인에서만 바뀐다.
    @Published private(set) var capturing = false
    /// 마이크 권한이 거부됐다. 화면이 안내를 띄울 때 쓴다.
    @Published private(set) var permissionDenied = false
    /// 음소거 UI 상태. 실제 판정은 `mutedFlag` 를 본다.
    @Published private(set) var muted = false

    /// 한 마디가 닫히면 임시 WAV URL 과 길이(초)를 **메인에서** 준다. 파일 정리는 호출부 몫.
    var onUtterance: ((URL, Double) -> Void)?

    // ── 판정 상수 ──────────────────────────────────────────────
    /// 이만큼 조용하면 "말이 끝났다". 짧으면 숨 고르는 사이에 잘리고, 길면 답이 굼뜨다.
    private let silenceToFinalize: TimeInterval = 1.8
    /// 이보다 짧은 소리는 버린다 — 기침·부딪힘이 전송되는 것을 막는다.
    private let minSpeechDuration: TimeInterval = 0.35
    /// 한 마디 상한. 서버 용량 상한과 끝없는 대기를 함께 막는다.
    private let maxUtteranceDuration: TimeInterval = 45
    /// 여는 문턱(RMS).
    private let openThreshold: Float = 0.015
    /// 캐릭터가 말하는 동안의 여는 문턱.
    private let openThresholdWhileCharacterSpeaks: Float = 0.045

    // ── 메인 ↔ 탭 스레드 사이의 유일한 다리 ─────────────────────
    private let mutedFlag = Atomic<Bool>(false)
    private let stopRequested = Atomic<Bool>(false)

    // ── 탭 콜백 스레드에서만 만진다 ────────────────────────────
    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private var file: AVAudioFile?
    private var fileURL: URL?
    private var speechStartedAt: TimeInterval = 0
    private var lastLoudAt: TimeInterval = 0
    private var writtenFrames: AVAudioFramePosition = 0

    private var running = false  // 메인에서만

    private static let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true
    )!

    // MARK: - 수명 (메인)

    /// 통화가 열릴 때 부른다. 권한이 없으면 요청하고, 거부면 `permissionDenied` 만 켠다.
    @MainActor
    func start() {
        guard !running else { return }
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                if granted { self.startEngine() } else { self.permissionDenied = true }
            }
        }
    }

    /// 통화가 닫힐 때 부른다. 담던 것은 탭이 마지막으로 정리한다.
    @MainActor
    func stop() {
        guard running else { return }
        running = false
        stopRequested.store(true, ordering: .releasing)
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        capturing = false
    }

    @MainActor
    func setMuted(_ value: Bool) {
        muted = value
        mutedFlag.store(value, ordering: .releasing)
        if value { capturing = false }
    }

    @MainActor
    private func startEngine() {
        guard !running else { return }
        stopRequested.store(false, ordering: .releasing)
        let input = engine.inputNode
        let native = input.outputFormat(forBus: 0)
        guard native.sampleRate > 0 else { return }
        converter = AVAudioConverter(from: native, to: Self.targetFormat)

        // 버퍼 하나 ≈ 0.1초. 판정 해상도와 오버헤드의 타협점이다.
        let frames = AVAudioFrameCount(native.sampleRate / 10)
        input.installTap(onBus: 0, bufferSize: frames, format: native) { [weak self] buffer, _ in
            self?.consume(buffer)
        }
        do {
            try engine.start()
            running = true
        } catch {
            AppTrace.record(error, context: "음성 입력 엔진 시작")
        }
    }

    // MARK: - 탭 콜백 스레드

    private func consume(_ buffer: AVAudioPCMBuffer) {
        if stopRequested.load(ordering: .acquiring) {
            discardUtterance()
            return
        }
        if mutedFlag.load(ordering: .acquiring) {
            // 음소거 순간 담던 반쪽짜리는 버린다 — 나중에 전송되면 안 된다.
            if file != nil { discardUtterance() }
            return
        }

        let rms = Self.rms(of: buffer)
        let now = ProcessInfo.processInfo.systemUptime
        let opening = file == nil
        let threshold = (opening && SpeechActivity.shared.isSpeaking)
            ? openThresholdWhileCharacterSpeaks
            : openThreshold

        if rms >= threshold { lastLoudAt = now }

        if opening {
            guard rms >= threshold else { return }
            beginUtterance(at: now)
        }
        append(buffer)

        if now - speechStartedAt >= maxUtteranceDuration {
            finalizeUtterance()
        } else if now - lastLoudAt >= silenceToFinalize {
            // 짧은 잡음이었으면 조용히 버린다 — 오류가 아니다.
            if lastLoudAt - speechStartedAt >= minSpeechDuration {
                finalizeUtterance()
            } else {
                discardUtterance()
            }
        }
    }

    private func beginUtterance(at now: TimeInterval) {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "utterance-\(UUID().uuidString).wav")
        do {
            file = try AVAudioFile(
                forWriting: url,
                settings: Self.targetFormat.settings,
                commonFormat: .pcmFormatInt16,
                interleaved: true
            )
        } catch {
            AppTrace.record(error, context: "음성 입력 파일 열기")
            return
        }
        fileURL = url
        speechStartedAt = now
        lastLoudAt = now
        writtenFrames = 0
        DispatchQueue.main.async { [weak self] in self?.capturing = true }
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard let file, let converter else { return }
        let ratio = Self.targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: Self.targetFormat, frameCapacity: capacity) else { return }
        var fed = false
        var conversionError: NSError?
        converter.convert(to: out, error: &conversionError) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard conversionError == nil, out.frameLength > 0 else { return }
        do {
            try file.write(from: out)
            writtenFrames += AVAudioFramePosition(out.frameLength)
        } catch {
            AppTrace.record(error, context: "음성 입력 파일 쓰기")
            discardUtterance()
        }
    }

    private func finalizeUtterance() {
        guard let url = fileURL else { return }
        let duration = Double(writtenFrames) / Self.targetFormat.sampleRate
        file = nil
        fileURL = nil
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.capturing = false
            self.onUtterance?(url, duration)
        }
    }

    private func discardUtterance() {
        file = nil
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        fileURL = nil
        DispatchQueue.main.async { [weak self] in self?.capturing = false }
    }

    // MARK: - 신호 크기

    private static func rms(of buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        return (sum / Float(buffer.frameLength)).squareRoot()
    }
}
