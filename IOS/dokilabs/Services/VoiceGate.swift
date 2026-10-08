import Combine
import Foundation

/// 말이 시작되고 끝나는 때를 스스로 판정해 **받아쓰기 구간을 여닫는다.**
///
/// 예전에는 사람이 버튼으로 구간을 열고 닫았다. 그 설계의 근거는 옳았다 —
/// 늘 받아쓰면 옆사람 말이나 TV 소리가 한 턴을 먹고, 요금도 통화 시간만큼 나간다.
/// 이 판정기는 그 우려를 버리지 않고 **누르는 손가락만 대신한다**: 구간은 여전히
/// 실제 발화 동안에만 열리고, 소음뿐이던 구간은 빈 자막으로 끝나 전송되지 않는다.
///
/// ## 재는 사람은 따로 있다
///
/// 크기는 `CallAudioDevice` 의 입력 탭이 실시간 스레드에서 재어 `MicActivity` 에
/// 남긴다. 여기서는 0.1초마다 그 창의 최대값을 읽어 **문턱과 시간만 따진다.**
/// 오디오 스레드에 아무것도 얹지 않는 것이 이 분리의 목적이다.
///
/// ## 여닫이가 비대칭인 이유
///
/// 열 때는 즉시, 닫을 때는 `silenceToClose` 를 기다린다. 말에는 단어 사이 빈틈이
/// 있어서 대칭으로 하면 문장 하나가 여러 토막으로 잘린다.
@MainActor
final class VoiceGate: ObservableObject {

    /// 지금 받아쓰기 구간이 열려 있는가. 화면의 "듣는 중" 표시가 이걸 본다.
    @Published private(set) var open = false
    /// 음소거. 켜면 열린 구간을 닫고 더는 열지 않는다.
    @Published private(set) var muted = false
    /// 현장 진단값. 로그가 수집되지 않는 환경에서도 입력 탭과 음량을 화면에서 본다.
    @Published private(set) var inputFrames: UInt64 = 0
    @Published private(set) var inputPeak: Double = 0

    /// 구간을 열어야 할 때. `setDictating(true)` 를 부르는 자리다.
    var onOpen: (() -> Void)?
    /// 구간을 닫아야 할 때. 확정 자막은 그 뒤 ctrl 채널로 온다.
    var onClose: (() -> Void)?

    // ── 문턱과 시간 ────────────────────────────────────────────
    //
    // 크기 단위는 int16 RMS 다. 무음 바닥은 컴포트 노이즈를 넣어도 100 밑이고
    // 말소리는 2000~8000 언저리라, 그 사이 넉넉한 곳에 둔다.

    /// 문턱·시간 값. 서버 app_config(voice.gate)가 원본이고, 빠지거나 잘못된 필드는
    /// 아래 기본값(지금까지의 상수)으로 떨어진다. 통화 하나 동안은 바뀌지 않는다.
    private let tuning = VoiceGateTuning.current

    /// 조용한 환경에서 문을 여는 최소 크기. 실제 문턱은 주변 소음에 맞춰 올라간다.
    private var openLevel: Double { tuning.openLevel }
    /// **캐릭터가 말하는 동안** 문을 여는 크기. 스피커 잔향이 마이크로 돌아와 문을
    /// 열면 캐릭터의 말이 사용자 발화로 둔갑한다. 에코 제거(AEC)가 걸러 주지만
    /// 완전하지 않아 한 겹 더 둔다. **이미 열려 있으면 올리지 않는다** — 끼어들기는
    /// 살아 있어야 한다.
    private var openLevelWhileCharacterSpeaks: Double { tuning.openLevelSpeaking }
    /// 이만큼 조용하면 말이 끝난 것으로 본다.
    private var silenceToClose: TimeInterval { tuning.silenceToClose }
    /// 이보다 짧게 끝난 구간은 열렸던 적이 없던 것으로 친다 — 기침·부딪힘.
    /// "응", "네"처럼 짧지만 유효한 발화를 버리지 않는다.
    private var minSpeech: TimeInterval { tuning.minSpeech }
    /// 한 구간의 상한. 받아쓰기가 끝없이 도는 것을 막는다.
    private var maxSpeech: TimeInterval { tuning.maxSpeech }
    /// 판정 주기.
    private let tick: TimeInterval = 0.1

    private var timer: Timer?
    private var openedAt: TimeInterval = 0
    private var lastLoudAt: TimeInterval = 0
    /// 닫혀 있을 때만 갱신하는 입력 소음 바닥(int16 RMS).
    /// 고정 RMS 하나만 쓰면 조용한 방에서는 작은 목소리를 놓치고,
    /// 시끄러운 방에서는 잡음을 발화로 오인한다.
    private lazy var noiseFloor: Double = tuning.noiseFloor

    // MARK: - 수명

    /// 통화가 열릴 때 부른다.
    func start() {
        guard timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: tick, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
        // 스크롤·시트가 떠 있어도 판정은 계속 돌아야 한다.
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// 통화가 닫힐 때 부른다. 열려 있던 구간은 닫고 나간다.
    func stop() {
        timer?.invalidate()
        timer = nil
        if open { close() }
    }

    func setMuted(_ value: Bool) {
        muted = value
        if value, open { close() }
    }

    // MARK: - 판정

    private func step() {
        let peak = MicActivity.shared.drainPeak()
        inputFrames = MicActivity.shared.frameCount
        inputPeak = peak
        guard !muted else { return }

        let now = ProcessInfo.processInfo.systemUptime

        // 발화가 닫혀 있을 때만 소음 바닥을 천천히 따라간다. 말소리 봉우리를
        // 바닥으로 학습하지 않도록 큰 입력은 업데이트에서 제외한다.
        if !open, peak > 0, peak < max(openLevel, noiseFloor * 2.4) {
            noiseFloor = noiseFloor * 0.92 + peak * 0.08
        }

        // 시작 문턱과 종료 문턱을 다르게 두는 hysteresis. 캐릭터 음성이 재생
        // 중일 때는 에코가 사용자 발화로 열리지 않도록 시작 문턱만 높인다.
        let adaptiveOpen = min(1800, max(openLevel, noiseFloor * 2.0))
        let adaptiveClose = min(1400, max(openLevel * 0.75, noiseFloor * 1.25))
        let threshold: Double
        if open {
            threshold = adaptiveClose
        } else if SpeechActivity.shared.isSpeaking {
            threshold = max(openLevelWhileCharacterSpeaks, adaptiveOpen)
        } else {
            threshold = adaptiveOpen
        }

        if peak >= threshold { lastLoudAt = now }

        if !open {
            guard peak >= threshold else { return }
            openedAt = now
            lastLoudAt = now
            open = true
            onOpen?()
            return
        }

        if now - openedAt >= maxSpeech {
            close()
        } else if peak < threshold && now - lastLoudAt >= silenceToClose {
            // 짧은 잡음이었으면 조용히 닫는다. 서버는 빈 자막을 줄 것이고,
            // 빈 자막은 전송되지 않는다 — 소음이 한 턴을 먹지 않는 자리다.
            close()
        }
    }

    private func close() {
        open = false
        onClose?()
    }

    /// 방금 닫힌 구간이 전송할 만한 길이였는가. 확정 자막이 왔을 때 호출부가 본다.
    func lastSpeechWasLongEnough() -> Bool {
        // 첫 음량 측정에도 tick 길이의 소리가 있다. 이를 빼면 짧은 답변을 누락한다.
        lastLoudAt - openedAt + tick + 0.000001 >= minSpeech
    }
}

/// `VoiceGate` 의 문턱·시간 값. 서버 app_config `voice.gate` JSON 을 읽는다.
///
/// `{"open_level":380,"open_level_speaking":1800,"silence_close_ms":1000,
///   "min_speech_ms":200,"max_speech_ms":45000,"noise_floor":180}`
///
/// 필드마다 따로 읽는다 — 하나가 빠지거나 타입이 틀려도 나머지는 살리고, 그 필드만
/// 기본값(서버 설정 전의 상수)으로 돈다. 0 이하 값도 잘못된 것으로 본다.
struct VoiceGateTuning: Equatable {
    var openLevel: Double = 380
    var openLevelSpeaking: Double = 1800
    var silenceToClose: TimeInterval = 1.0
    var minSpeech: TimeInterval = 0.20
    var maxSpeech: TimeInterval = 45
    var noiseFloor: Double = 180

    static var current: VoiceGateTuning {
        VoiceGateTuning(json: RemoteConfig.string("voice.gate"))
    }

    init() {}

    init(json: String) {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        func positive(_ key: String) -> Double? {
            guard let number = object[key] as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID()
            else { return nil }
            let value = number.doubleValue
            return value.isFinite && value > 0 ? value : nil
        }
        if let v = positive("open_level") { openLevel = v }
        if let v = positive("open_level_speaking") { openLevelSpeaking = v }
        if let v = positive("silence_close_ms") { silenceToClose = v / 1000 }
        if let v = positive("min_speech_ms") { minSpeech = v / 1000 }
        if let v = positive("max_speech_ms") { maxSpeech = v / 1000 }
        if let v = positive("noise_floor") { noiseFloor = v }
    }
}
