import AVFoundation
import Combine
import CoreImage
import Synchronization
import StoreKit
import SwiftUI
import UIKit

/// 통화 화면의 전면 카메라를 **폰 안에서만** 읽어 표정·손짓 관찰을 모은다.
///
/// 지키는 것
/// - 프레임은 메모리에서 읽고 버린다. 디스크에 쓰지 않고, 서버로 보내지 않는다.
/// - WebRTC 에 영상 트랙을 얹지 않는다. 통화 회선(`RtcVoiceSession`)은 소리만 오간다.
/// - 오디오 세션을 건드리지 않는다. 캡처 세션에 마이크 입력을 넣지 않고,
///   `automaticallyConfiguresApplicationAudioSession` 도 끈다 — 오디오 세션의 주인은
///   `CallAudioDevice` 하나다(.playAndRecord/.voiceChat). 카메라가 그걸 바꾸면 마이크가 죽는다.
/// - 얼굴이 둘 이상 보이면 분석을 멈추고(아무것도 내지 않음) `multiplePeople` 만 알린다.
/// - 앱이 백그라운드로 가면 스스로 끈다. 통화 종료·화면 이탈은 화면이 `stop()` 을 부른다.
///
/// 분석은 최대 10Hz, 사람이 안 보이면 3Hz. 한 장 처리가 길면 그 1.6배만큼 쉰다(시험 앱과 같은 규칙).
@MainActor
final class CallCameraObserver: ObservableObject {
    enum State: Equatable {
        case off
        case starting
        case running
        /// 카메라 권한이 거부·제한됨.
        case denied
        /// 전면 카메라를 열 수 없음(시뮬레이터 등).
        case unavailable
    }

    @Published private(set) var state: State = .off
    /// 얼굴이 둘 이상 보여 분석을 멈춘 상태.
    @Published private(set) var multiplePeople = false

    var isOn: Bool { state == .starting || state == .running }

    // MARK: 진단 표시(시험용)

    /// 진단 표시를 켜 둔 동안만 분석 큐가 매 프레임 상태를 보낸다. 끄면 비운다.
    var debugEnabled = false {
        didSet {
            guard debugEnabled != oldValue else { return }
            pipeline.setDebug(debugEnabled)
            if !debugEnabled { debugFrame = nil }
        }
    }
    /// 지금 프레임에서 본 것(진단 표시용). 서버로 가지 않는다.
    @Published private(set) var debugFrame: ObservationDebugFrame?
    /// 마지막으로 턴에 실어 보낸 관찰.
    @Published private(set) var debugLastSent: ObservationDebugSent?

    /// 지금 턴을 보내면 실릴 관찰 — 버퍼 사본으로 계산해서 실제 보낼 것은 건드리지 않는다.
    func debugPendingJSON(now: Date = Date()) -> String {
        guard state == .running else { return "(카메라 꺼짐)" }
        if let since = multiplePeopleSince {
            return Self.debugText(ObservationContract.payload(camera: .on, drained: [], multiplePeopleFor: now.timeIntervalSince(since)))
        }
        var copy = buffer
        return Self.debugText(ObservationContract.payload(camera: .on, drained: copy.drainForTurn(now: now)))
    }

    nonisolated static func debugText(_ payload: ObservationPayload?) -> String {
        guard let payload else { return "(없음)" }
        return String(decoding: payload.json, as: UTF8.self)
    }

    /// 진단 표시를 쓸 수 있는 빌드인가. 운영 설정이 있으면 그걸 따르고, 없으면 TestFlight·개발 빌드에서만.
    static let debugConfigKey = "call.observation_debug_enabled"

    static func debugAllowed() async -> Bool {
        let configured = RemoteConfig.string(debugConfigKey)
        if !configured.isEmpty { return RemoteConfig.bool(debugConfigKey, fallback: false) }
        #if DEBUG
        return true
        #else
        guard case .verified(let transaction) = try? await AppTransaction.shared else { return false }
        return transaction.environment == .sandbox || transaction.environment == .xcode
        #endif
    }

    /// 미리보기 화면이 붙는 세션. 영상은 이 세션 밖으로 나가지 않는다.
    var captureSession: AVCaptureSession { pipeline.session }

    private let pipeline = CameraPipeline()
    private var buffer = ObservationBuffer()
    private var multiplePeopleSince: Date?
    /// 켜기 요청 번호. 권한을 묻는 사이 `stop()` 이 오면 늦게 끝난 켜기를 버린다.
    private var startRequest = 0
    private var backgroundObserver: NSObjectProtocol?

    init() {
        pipeline.onSnapshot = { [weak self] snapshot in
            guard let self else { return }
            Task { @MainActor in self.receive(snapshot) }
        }
        pipeline.onMultiplePeople = { [weak self] multiple in
            guard let self else { return }
            Task { @MainActor in self.receiveMultiplePeople(multiple) }
        }
        pipeline.onDebug = { [weak self] frame in
            guard let self else { return }
            Task { @MainActor in
                guard self.debugEnabled, self.state == .running else { return }
                self.debugFrame = frame
            }
        }
        pipeline.onUnavailable = { [weak self] in
            guard let self else { return }
            Task { @MainActor in self.markUnavailable() }
        }
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    deinit {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        pipeline.shutdown()
    }

    /// 권한을 확인(필요하면 묻고)한 뒤 카메라를 켠다.
    func start() async {
        guard !isOn else { return }
        startRequest += 1
        let request = startRequest
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard granted else { state = .denied; return }
        default:
            state = .denied
            return
        }
        // 권한을 묻는 사이 화면이 닫혔거나 끄라는 요청이 왔으면 켜지 않는다.
        guard request == startRequest, !isOn else { return }
        state = .starting
        multiplePeople = false
        multiplePeopleSince = nil
        buffer.reset()
        pipeline.start()
        state = .running
    }

    /// 끈다. 모아 둔 관찰도 버린다 — 끈 뒤의 턴에 실리면 안 된다.
    func stop() {
        let wasOn = isOn
        startRequest += 1
        if state != .denied { state = .off }
        multiplePeople = false
        multiplePeopleSince = nil
        buffer.reset()
        if wasOn { pipeline.stop() }
    }

    /// 사용자가 말하는 중인가(마이크 문). 말하는 동안에는 입이 계속 움직여서 엔진이 입 모양 항목을 내지 않는다.
    func setUserSpeaking(_ speaking: Bool) {
        pipeline.setSpeaking(speaking)
    }

    /// 거부 안내를 닫았을 때.
    func acknowledgeDenied() {
        if state == .denied { state = .off }
    }

    /// 이번 사용자 턴에 실을 관찰(계약 v1 wire). 카메라가 꺼져 있으면 nil — 요청에 싣지 않는다.
    ///
    /// 지난 턴 이후 본 것을 꺼낸다. 여러 사람이 보이는 중이면 `status.multiple_people` 하나뿐이다.
    func observationForTurn(now: Date = Date()) -> ObservationPayload? {
        guard state == .running else {
            buffer.reset()
            return nil
        }
        let payload: ObservationPayload?
        if let since = multiplePeopleSince {
            payload = ObservationContract.payload(camera: .on, drained: [], multiplePeopleFor: now.timeIntervalSince(since))
        } else {
            payload = ObservationContract.payload(camera: .on, drained: buffer.drainForTurn(now: now))
        }
        if debugEnabled { debugLastSent = ObservationDebugSent(at: now, json: Self.debugText(payload)) }
        return payload
    }

    /// 캐릭터가 먼저 반응할 행동 하나(계약 v1, 항목 하나). `keys` 에 있는 공개 열쇠 중 `maxAge` 초 안에 본
    /// 가장 최근 것. 없거나 카메라가 꺼져 있으면 nil. 꺼내지 않으므로 다음 턴에도 그대로 실린다.
    func reactionObservation(keys: Set<String>, maxAge: TimeInterval = 1.5, now: Date = Date()) -> ObservationPayload? {
        guard state == .running, multiplePeopleSince == nil, !keys.isEmpty else { return nil }
        let item = buffer.peek(now: now).lazy
            .compactMap { ObservationContract.publicItem(for: $0) }
            .first { keys.contains($0.key) && $0.ago <= maxAge }
        guard let item else { return nil }
        return ObservationContract.encode(camera: .on, items: [item])
    }

    private func receive(_ snapshot: ObservationSnapshot) {
        guard state == .running, !multiplePeople else { return }
        buffer.ingest(snapshot)
    }

    private func receiveMultiplePeople(_ multiple: Bool) {
        guard isOn else { return }
        multiplePeople = multiple
        if multiple {
            // 여러 사람이 보이면 그 앞에 모은 것도 버린다. 그 화면 속 누구에 대해서도 말하지 않는다.
            multiplePeopleSince = multiplePeopleSince ?? Date()
            buffer.reset()
        } else {
            multiplePeopleSince = nil
        }
    }

    private func markUnavailable() {
        guard isOn else { return }
        state = .unavailable
        multiplePeople = false
        multiplePeopleSince = nil
        buffer.reset()
        pipeline.stop()
    }
}

// MARK: - 캡처·분석 (메인 밖)

/// 캡처 세션과 분석 큐를 가진다. 메인 액터 밖에서 돈다.
///
/// 상태는 두 큐에 나뉜다: 세션 설정·시작·정지는 `sessionQueue`, 프레임 분석과 추적기
/// 상태는 `analysisQueue`(프레임 콜백이 오는 큐). 메인에서는 `generation` 만 바꾼다.
nonisolated private final class CameraPipeline: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "dokilabs.call-camera.session")
    private let analysisQueue = DispatchQueue(label: "dokilabs.call-camera.analysis", qos: .userInitiated)

    var onSnapshot: (@Sendable (ObservationSnapshot) -> Void)?
    var onMultiplePeople: (@Sendable (Bool) -> Void)?
    var onUnavailable: (@Sendable () -> Void)?
    var onDebug: (@Sendable (ObservationDebugFrame) -> Void)?

    /// 켤 때마다 올린다. 끈 뒤에 늦게 도착한 프레임은 이 값으로 버린다.
    private let generation = Atomic<Int>(0)
    private let running = Atomic<Bool>(false)
    private let speaking = Atomic<Bool>(false)
    private let debug = Atomic<Bool>(false)
    private let motion = PhoneMotionListener()

    // sessionQueue 전용
    private var configured = false

    // analysisQueue 전용
    private var engine: Engine?
    private var engineLoaded = false
    private var runGeneration = -1
    private var tracker = ObservationTracker()
    private var startedAt: CFAbsoluteTime = 0
    private var lastAt: CFAbsoluteTime = 0
    private var lastMs = 0.0
    private var idle = false
    private var smooth: [String: Double] = [:]
    private var shapeHistory: [[String]] = []
    private var multiple = false
    private var lastMultipleAt: CFAbsoluteTime = 0
    private var lastEmitAt: CFAbsoluteTime = 0
    private var lastEmitKeys: [String] = []
    private var lastDebugAt: CFAbsoluteTime = 0

    /// 두 얼굴이 사라진 뒤 이만큼 한 사람이어야 다시 읽는다.
    private static let multipleClearAfter: CFTimeInterval = 1.0
    /// 같은 내용이면 이 간격보다 자주 메인으로 보내지 않는다(지속시간만 갱신).
    private static let emitInterval: CFTimeInterval = 0.5

    func start() {
        generation.add(1, ordering: .sequentiallyConsistent)
        running.store(true, ordering: .sequentiallyConsistent)
        sessionQueue.async { [self] in
            if !configured {
                guard configure() else {
                    running.store(false, ordering: .sequentiallyConsistent)
                    onUnavailable?()
                    return
                }
                configured = true
            }
            guard running.load(ordering: .sequentiallyConsistent), !session.isRunning else { return }
            session.startRunning()
        }
        // 모델은 처음 켤 때 한 번 읽는다(SigLIP2 88MB). 첫 프레임을 기다리게 하지 않으려고 미리.
        analysisQueue.async { [self] in loadEngineIfNeeded() }
        motion.start()
    }

    func stop() {
        generation.add(1, ordering: .sequentiallyConsistent)
        running.store(false, ordering: .sequentiallyConsistent)
        motion.stop()
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func setSpeaking(_ value: Bool) {
        speaking.store(value, ordering: .relaxed)
    }

    func setDebug(_ value: Bool) {
        debug.store(value, ordering: .relaxed)
    }

    /// 진단 표시용 한 장 요약. 초당 4번까지만 메인으로 보낸다.
    private func emitDebug(now: CFAbsoluteTime, reading: Reading, frame: FrameState?, shapes: [String],
                           groups: [(String, [(key: String, text: String)])]) {
        guard debug.load(ordering: .relaxed), now - lastDebugAt >= 0.25 else { return }
        lastDebugAt = now
        let top = smooth.sorted { $0.value > $1.value }.prefix(4).map { String(format: "%@ %.2f", $0.key, $0.value) }
        let hands = reading.hands.map { hand -> String in
            let best = hand.probs.max { $0.value < $1.value }
            let prob = best.map { String(format: " (%@ %.2f)", $0.key, $0.value) } ?? ""
            return "\(hand.side.isEmpty ? "?" : hand.side) \(hand.shape ?? "-")\(prob)"
        }
        let live = groups.flatMap { group, entries in entries.map { "\(group) · \($0.text)  [\($0.key)]" } }
        onDebug?(ObservationDebugFrame(
            ms: reading.ms,
            faceCount: reading.faceCount,
            speaking: frame?.speaking ?? speaking.load(ordering: .relaxed),
            faceWords: frame?.face?.on.sorted() ?? [],
            topProbs: top,
            hands: hands,
            stableShapes: shapes,
            live: live
        ))
    }

    /// 주인이 사라질 때. 세션을 멈춘다. 콜백은 주인을 약하게 잡고 있어 그대로 둬도 된다
    /// (분석 큐가 읽는 중에 nil 로 바꾸면 경합이 난다).
    func shutdown() {
        stop()
    }

    private func configure() -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // 영상만 받는다. 오디오 세션은 통화(CallAudioDevice)가 단독으로 쥔다.
        session.automaticallyConfiguresApplicationAudioSession = false
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: analysisQueue)
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        // 세로로 세운 그림을 받는다. 분석 프레임은 거울처럼 뒤집지 않는다
        // (왼손·오른손은 Vision 이 손 모양으로 정한다 — 시험 앱과 같은 설정). 미리보기만 뒤집는다.
        if let connection = output.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
        }
        return true
    }

    private func loadEngineIfNeeded() {
        guard !engineLoaded else { return }
        engineLoaded = true
        engine = Engine(files: .bundled())
    }

    private func resetRun(_ current: Int) {
        runGeneration = current
        tracker = ObservationTracker()
        startedAt = CFAbsoluteTimeGetCurrent()
        lastAt = 0
        lastMs = 0
        idle = false
        smooth = [:]
        shapeHistory = []
        multiple = false
        lastMultipleAt = 0
        lastEmitAt = 0
        lastEmitKeys = []
        lastDebugAt = 0
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard running.load(ordering: .relaxed) else { return }
        let current = generation.load(ordering: .relaxed)
        if current != runGeneration { resetRun(current) }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastAt >= max(idle ? 0.33 : 0.1, min(0.5, lastMs / 1000 * 1.6)) else { return }
        loadEngineIfNeeded()
        guard let engine, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAt = now

        // 프레임은 이 함수 안에서만 산다. 저장·전송하지 않는다.
        let reading = engine.analyze(CIImage(cvPixelBuffer: pixels))
        lastMs = reading.ms
        idle = !reading.face && reading.hands.isEmpty

        // 끈 사이에 분석이 끝났으면 버린다.
        guard running.load(ordering: .relaxed), generation.load(ordering: .relaxed) == current else { return }

        if reading.faceCount >= 2 {
            emitDebug(now: now, reading: reading, frame: nil, shapes: [], groups: [("상태", [(key: "multiple", text: "여러 명 — 분석 멈춤")])])
            lastMultipleAt = now
            if !multiple {
                multiple = true
                onMultiplePeople?(true)
            }
            return
        }
        if multiple {
            guard now - lastMultipleAt >= Self.multipleClearAfter else { return }
            multiple = false
            onMultiplePeople?(false)
        }

        if reading.face {
            smooth = smooth.isEmpty ? reading.probs : reading.probs.merging(smooth) { new, old in old * 0.6 + new * 0.4 }
        } else {
            smooth = [:]
        }
        shapeHistory.append(reading.hands.compactMap(\.shape))
        if shapeHistory.count > 5 { shapeHistory.removeFirst() }
        let shapes = HandRules.allShapes.filter { word in shapeHistory.filter { $0.contains(word) }.count >= 3 }
        let time = now - startedAt
        var frame = FrameState.make(time: time, reading: reading, engine: engine, smooth: smooth, shapes: shapes)
        // 소리 분류(SoundListener)는 돌리지 않는다: 통화 중 마이크는 WebRTC(CallAudioDevice)가 쥐고 있고,
        // 두 번째 캡처를 열거나 오디오 세션을 바꾸면 통화 마이크가 죽는다. 그래서 sound.* 는 나오지 않는다.
        // 말하는 중인지는 통화의 마이크 문(VoiceGate)에서 받는다.
        frame.speaking = speaking.load(ordering: .relaxed)
        frame.device = motion.current()
        let observed = tracker.observe(frame)
        emitDebug(now: now, reading: reading, frame: frame, shapes: shapes, groups: observed.groups)

        let observedAt = Date()
        var items: [ObservationItem] = []
        for (group, entries) in observed.groups {
            // 짧은 사건과 소리는 지속시간이 없다.
            let instant = group == "방금" || group == "소리"
            for entry in entries {
                let detail = tracker.details[entry.key] ?? TrackerDetail()
                items.append(ObservationItem(
                    internalKey: entry.key,
                    duration: instant ? 0 : tracker.seconds(of: entry.key, at: time),
                    observedAt: observedAt,
                    kind: instant ? .event : .state,
                    detail: detail
                ))
                // 손 흔들기는 손 모양과 따로, 한 번만 보내는 사건으로 낸다.
                if let hand = detail.hand, hand.waving {
                    var wave = detail
                    wave.weak = false
                    items.append(ObservationItem(
                        internalKey: "hand-wave-" + (hand.side.isEmpty ? "?" : hand.side),
                        duration: 0,
                        observedAt: observedAt,
                        kind: .event,
                        detail: wave
                    ))
                }
            }
        }
        guard !items.isEmpty else { return }
        let keys = items.map(\.internalKey).sorted()
        guard keys != lastEmitKeys || now - lastEmitAt >= Self.emitInterval else { return }
        lastEmitKeys = keys
        lastEmitAt = now
        onSnapshot?(ObservationSnapshot(items: items, observedAt: observedAt))
    }
}

// MARK: - 진단 표시

/// 진단 표시에 그릴 한 장 요약. 열쇠·확률·문장뿐이고 사진·좌표는 없다.
nonisolated struct ObservationDebugFrame: Equatable, Sendable {
    let ms: Double
    let faceCount: Int
    let speaking: Bool
    let faceWords: [String]
    /// 표정 분류기 확률 상위(평활 후).
    let topProbs: [String]
    /// 손마다 "오른손 v_sign (v_sign 0.91)".
    let hands: [String]
    /// 최근 5장 중 3장 이상 본 손 모양 — 추적기에 들어가는 값.
    let stableShapes: [String]
    /// 추적기가 지금 켜 둔 것. "무리 · 문장  [내부 열쇠]".
    let live: [String]
}

nonisolated struct ObservationDebugSent: Equatable, Sendable {
    let at: Date
    let json: String
}

// MARK: - 미리보기

/// 자기 화면(셀프 뷰). 전면 카메라라 거울처럼 뒤집어 보여 준다 — 분석 프레임은 뒤집지 않는다.
struct CallCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.configureConnection()
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        if uiView.previewLayer.session !== session { uiView.previewLayer.session = session }
        uiView.configureConnection()
    }

    final class PreviewView: UIView {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        func configureConnection() {
            guard let connection = previewLayer.connection else { return }
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // 세션이 입력을 붙인 뒤에야 연결이 생긴다.
            configureConnection()
        }
    }
}
