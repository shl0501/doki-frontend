// 앱 이식본: ondevice-observation-handoff/tools/vision-poc/Observation.swift (2026-10-09). 타입에 nonisolated 만 붙였다(분석 큐에서 돈다).
// LLM 에 넘길 관찰 메모를 만든다. **해석하지 않고, 보이는 것을 항목별로 세분화해서.**
// 하품·놀람·비웃음 같은 판단은 LLM 이 항목들을 조합해 한다.
//
// 항목
//   [얼굴] 인상(분류기: 웃음·찡그림, 확신은 말투로) · 입(벌림 정도, 입꼬리, 옆으로 넓어짐)
//          · 눈(양쪽 따로: 뜸/가늘게/감음) · 눈썹(올라감/내려감) · 고개(돌림·숙임·기울임) · 거리 · 화면 속 위치
//   [손]   손마다: 모양(분류기) · 편 손가락 · 위치(얼굴 부위) · 높이 · 움직임(흔듦/움직임/가만히)
//          두 손: 맞닿음
//   [방금] 끄덕임 · 도리도리 등 짧은 사건
//   [소리] 웃음소리·기침·재채기·박수·음악·개 짖는 소리 … (말이 아닌 소리. iOS 앱의 SoundListener 가 넣는다)
//   [화면] 밝기 · 사람 수 · 사람 안 보임
//   각 항목에 1.5초 넘게 이어지면 "N초째".
//
// 기준값은 골든셋 사진 분포에서 잡은 출발값이다(2026-09-30). 사람마다 평소 얼굴이 달라 눈썹·입꼬리는 틀리기 쉽다.
import CoreGraphics
import Foundation

nonisolated struct FaceState {
    var measure: FaceMeasure
    var probs: [String: Double]        // 표정 분류기 확률 (부드럽게 섞은 것)
    var on: [String]                   // 문턱을 넘은 표정 낱말 (가림으로 끈 것은 빠짐)
    var yaw: Double, pitch: Double, roll: Double   // 도. 얼굴 상자 요청(연속값)에서
    var eyesCovered: Bool, mouthCovered: Bool
}

nonisolated struct FrameState {
    var time: Double
    var face: FaceState?
    var faceCount: Int
    var hands: [Hand]
    var stableShapes: [String]         // 최근 몇 번에 걸쳐 굳은 손 모양
    var brightness: Double             // 0~255
    var imageSize: CGSize
    var sounds: [(key: String, text: String)] = []   // 방금 들린 소리 (말소리는 뺀 것). 소리 분류기가 있을 때만
    var speaking = false               // 말소리가 들리는 중 → 입 모양 항목을 내지 않는다
    var animals: [String] = []         // "cat" · "dog"
    var scene: [String] = []           // Engine.sceneWords 의 열쇠 (food, drink, outdoor …)
    var body: BodyState? = nil
    var tongue: Double? = nil          // 혀 내밀기 확률
    var tongueThreshold = 0.5
    var device: [(key: String, text: String)] = []   // 폰 상태 (iOS: 동작 센서·시각)
}

nonisolated struct BodyState {
    var armsUp = false          // 두 손목이 코보다 위
    var shoulderTilt = 0.0      // 어깨선의 기울기(도). 0 이 수평
}

nonisolated enum Levels {
    // 입 (눈 사이 거리 = 1 로 맞춘 비율)
    static let mouthSlight = 0.10, mouthWide = 0.38          // 입 안쪽 높이 ÷ 입 너비. 무표정 0.04 · 웃음 0.20 · 입 벌림 0.70
    static let cornerUp = 0.04, cornerDown = -0.04           // 입꼬리. 무표정 −0.01 · 웃음 0.06
    static let mouthStretch = 0.93                           // 입 너비. 무표정 0.78 · 웃음 0.98
    // 눈 (눈 높이 ÷ 눈 너비). 무표정 0.30 · 웃음 0.26 · 눈 감음 0.16
    static let eyeClosed = 0.18, eyeNarrow = 0.23
    // 눈썹 (눈썹이 눈보다 얼마나 위). 무표정 0.29 · 찡그림 0.22
    static let browDown = 0.23, browUp = 0.37
    // 고개 (도)
    static let turnSlight = 15.0, turnMuch = 30.0, nod = 15.0, tilt = 15.0
    // 거리: 얼굴 너비 ÷ 화면 너비
    static let veryClose = 0.45, close = 0.25, far = 0.10
    // 밝기
    static let dark = 45.0, bright = 215.0
}

/// 그 사람의 평소 얼굴. 얼굴이 보이기 시작한 뒤 처음 몇 초의 중앙값.
/// 눈 모양·눈썹 높이·입꼬리는 사람마다 평소 값이 달라서, 여러 사람의 평균과 견주면 늘 "가늘게 뜸" 같은 말이 붙는다
/// (2026-09-30 사용자 라이브 시험에서 첫마디부터 "왜 눈을 가늘게 떠?" 가 나왔다).
nonisolated struct PersonalBaseline {
    // 통화 내내 갱신한다: 최근 2분의 중앙값. 처음 5초만 쓰면 그때 웃고 있던 사람은 통화 내내 기준이 틀어진다.
    // 중앙값이라 잠깐씩 짓는 표정은 기준을 움직이지 못한다. (한 장의 무표정을 기준으로 삼는 "one-frame calibration" 을
    // 여러 프레임의 중앙값으로 바꾼 것. 참고: Siamese one-frame calibration, arXiv 2409.00240)
    static let seconds = 5.0          // 이만큼 모이면 첫 기준을 낸다
    static let window = 120.0         // 최근 이만큼만 본다
    var samples: [(t: Double, r: [String: Double])] = []
    var lastSampleAt = -1.0
    var lastComputedAt = -100.0
    var values: [String: Double]?

    mutating func add(_ r: [String: Double], at t: Double) {
        guard t - lastSampleAt >= 0.5 else { return }      // 1초에 두 번만 모은다
        lastSampleAt = t
        samples.append((t, r))
        samples.removeAll { t - $0.t > Self.window }
        guard let first = samples.first, t - first.t >= Self.seconds - 0.5, samples.count >= 8, t - lastComputedAt >= 5 else { return }
        lastComputedAt = t
        var out: [String: Double] = [:]
        for k in r.keys {
            let v = samples.compactMap { $0.r[k] }.sorted()
            if !v.isEmpty { out[k] = v[v.count / 2] }
        }
        values = out
    }
}

/// (앱 이식에서 추가) 열쇠 문자열에 담기지 않는 구조 정보. 공개 계약으로 바꿀 때 쓴다 —
/// 손 열쇠 같은 가변 문자열을 다시 파싱하지 않으려고, 열쇠를 만드는 자리에서 같이 남긴다.
nonisolated struct TrackerDetail: Equatable, Sendable {
    /// 엔진이 말투를 낮춘 것(“~것 같음”): 확률이 0.8(표정·눈) / 0.85(손 모양·두 손·혀) 아래.
    var weak = false
    /// 최근 5분에 몇 번째인가(2 이상일 때만).
    var count: Int?
    /// `returned`: 몇 초 동안 안 보였나.
    var gapSeconds: Int?
    /// 한 손 항목이면 그 손의 모양·좌우·위치.
    var hand: HandDetail?
}

nonisolated struct HandDetail: Equatable, Sendable {
    /// 굳은 손 모양(`HandRules.allShapes` 중 하나). nil 이면 모양 없이 손만 보임.
    var shape: String?
    /// "왼손" · "오른손" · "" (모름 또는 두 손이 같은 쪽으로 읽힘)
    var side: String
    /// `HandRules.place` 의 이름("코·입", "몸 앞", "얼굴 없이 손만" …)
    var place: String
    /// 좌우로 흔드는 중
    var waving: Bool
}

nonisolated final class ObservationTracker {
    /// (앱 이식에서 추가) 마지막 `observe` 의 열쇠별 구조 정보.
    private(set) var details: [String: TrackerDetail] = [:]
    private var eventGaps: [String: Int] = [:]
    private var history: [FrameState] = []
    private(set) var baseline = PersonalBaseline()
    private var since: [String: Double] = [:]
    private var lastSeen: [String: Double] = [:]
    private(set) var lastKey = ""
    private(set) var log: [String] = []
    let window = 1.6            // 움직임을 볼 시간(초)
    let steady = 0.6            // 이만큼 이어져야 넘긴다
    // 사건: 잠깐 띄웠다 내리는 것 ("방금 돌아옴", "눈을 가렸다가 뗌")
    private var events: [(key: String, text: String, until: Double)] = []
    private var absentSince: Double?
    private var eyesCoveredSince: Double?
    // 횟수: 같은 일이 최근 5분에 몇 번째인가
    private var occurrences: [String: [Double]] = [:]
    private var keptBefore = Set<String>()
    static let countable = ["mouth-wide", "eyes-closed", "tongue", "arms-up", "snd-sneeze", "snd-cough", "snd-laugh", "snd-sigh", "wave", "returned", "wink"]
    // 깜빡임
    private var blinkTimes: [Double] = []
    private var eyesWereOpen = true
    // 윙크: 한쪽 눈만 감긴 상태가 시작된 때와 이어진 프레임 수
    private var oneEyeSince: Double?
    private var oneEyeFrames = 0
    private var oneEyeLast = 0.0
    private var lastHeadMotionAt = -100.0

    /// 이번 프레임의 관찰. (열쇠, 문장) 목록 — 열쇠는 변화를 셀 때, 문장은 LLM 에 넘길 때.
    func observe(_ f: FrameState) -> (groups: [(String, [(key: String, text: String)])], changed: Bool) {
        history.append(f)
        history.removeAll { f.time - $0.time > window }
        details = [:]
        var face: [(key: String, text: String)] = []
        var hand: [(key: String, text: String)] = []
        let move: [(key: String, text: String)] = []
        var scene: [(key: String, text: String)] = []
        var bodyItems: [(key: String, text: String)] = []
        var around: [(key: String, text: String)] = []

        // ---- 사건: 자리를 비웠다 돌아옴
        if f.face == nil && f.hands.isEmpty {
            if absentSince == nil { absentSince = f.time }
        } else if f.face != nil {
            if let a = absentSince, f.time - a >= 5 {
                events.append(("returned", "방금 화면에 돌아옴(\(Int(f.time - a))초 동안 안 보였음)", f.time + 6))
                eventGaps["returned"] = Int(f.time - a)
            }
            absentSince = nil
        }

        // ---- 화면
        if f.brightness < Levels.dark { scene.append(("dark", "화면이 어두움")) }
        if f.brightness > Levels.bright { scene.append(("bright", "화면이 너무 밝음")) }
        if f.face == nil && f.hands.isEmpty { scene.append(("absent", "화면에 사람이 안 보임")) }
        if f.faceCount >= 2 { scene.append(("people", "얼굴이 \(f.faceCount)개 보임")) }

        // ---- 얼굴
        if let s = f.face {
            let r = s.measure.ratios
            // 평소 얼굴: 비율 + 고개 각도. 노트북 카메라는 눈보다 위에 있어 화면을 보는 평소 자세가 "숙임" 으로 잡힌다
            // (2026-09-30 라이브: 첫 인사부터 "고개를 숙임" → 하루가 "왜 힘이 없어 보여?")
            var withPose = r
            withPose["yaw"] = s.yaw; withPose["pitch"] = s.pitch; withPose["roll"] = s.roll
            // 표정 낱말이 켜져 있어도 모은다. 평소 얼굴이 웃는 상인 사람은 낱말이 늘 켜져 있어 기준을 영영 못 모으기 때문이다
            if !s.eyesCovered && !s.mouthCovered && abs(s.yaw) < 25 { baseline.add(withPose, at: f.time) }
            let base = baseline.values
            // 인상 (분류기)
            for (w, strong, weak) in [("smile", "웃고 있음", "웃는 것 같음"), ("frown", "찡그리고 있음", "찡그린 것 같음")] where s.on.contains(w) {
                face.append(("imp-" + w, (s.probs[w] ?? 0) >= 0.8 ? strong : weak))
                if (s.probs[w] ?? 0) < 0.8 { details["imp-" + w, default: TrackerDetail()].weak = true }
            }
            // 입
            if s.mouthCovered {
                face.append(("mouth-covered", "입이 손에 가려짐"))
            } else if !f.speaking {      // 말하는 동안에는 입이 계속 움직인다. 입 벌림·입꼬리를 사실로 넘기지 않는다
                let gap = r["mouthGap"] ?? 0
                if gap >= Levels.mouthWide { face.append(("mouth-wide", "입을 크게 벌림")) }
                else if gap >= Levels.mouthSlight { face.append(("mouth-slight", "입을 살짝 벌림")) }
                // 입꼬리·눈썹·눈 모양은 평소 얼굴이 모인 뒤에만, 평소보다 달라졌을 때 말한다
                if let base {
                    let lift = (r["cornerLift"] ?? 0) - (base["cornerLift"] ?? 0)
                    if lift >= 0.04 { face.append(("corner-up", "입꼬리가 평소보다 올라감")) }
                    else if lift <= -0.04 { face.append(("corner-down", "입꼬리가 평소보다 내려감")) }
                }
                if (r["mouthWidth"] ?? 0) >= Levels.mouthStretch { face.append(("mouth-stretch", "입이 옆으로 넓어짐")) }
                // 입술 오므림: 입이 평소보다 좁아지고 벌어지지 않음
                if let bw = base?["mouthWidth"], let w = r["mouthWidth"], w <= bw * 0.86, gap < Levels.mouthSlight {
                    face.append(("pout", "입술을 오므려 내민 것 같음"))
                }
                // 혀 내밀기 (분류기)
                if let t = f.tongue, t >= f.tongueThreshold {
                    face.append(("tongue", t >= 0.85 ? "혀를 내밀고 있음(메롱)" : "혀를 내민 것 같음"))
                    if t < 0.85 { details["tongue", default: TrackerDetail()].weak = true }
                }
            }
            // 눈 (사람 기준 왼쪽/오른쪽이 아니라 화면 기준. 거울 문제를 피하려고 "한쪽" 으로만 말한다)
            if s.eyesCovered {
                face.append(("eyes-covered", "눈이 손에 가려짐"))
                if eyesCoveredSince == nil { eyesCoveredSince = f.time }
            } else {
                if let c = eyesCoveredSince, f.time - c >= 0.8 { events.append(("peekaboo", "손으로 눈을 가렸다가 뗌", f.time + 4)) }
                eyesCoveredSince = nil
                let a = r["eyeOpenLeft"] ?? 0.3, b = r["eyeOpenRight"] ?? 0.3
                // 평소 눈 크기의 몇 배인가. 평소 값이 없으면 판단하지 않는다(2 = 평소대로)
                let ba = base?["eyeOpenLeft"], bb = base?["eyeOpenRight"]
                func level(_ v: Double, _ b: Double?) -> Int {
                    guard let b, b > 0 else { return 2 }
                    let k = v / b
                    return k <= 0.55 ? 0 : k <= 0.78 ? 1 : 2
                }
                let (la, lb) = (level(a, ba), level(b, bb))
                // 두 눈 감음은 분류기만 믿는다(골든셋 88%). 눈 비율은 안경·눈 모양에 따라 사람마다 크게 달라
                // 비율만으로 "감음" 이라 하면 눈 뜬 사람을 감았다고 한다(골든셋 064).
                // 한쪽 눈만 감음: Apple 의 눈 윤곽은 감은 눈에서도 납작해지지 않는다. 실제 윙크 사진 8장에서 감은 눈이
                // 뜬 눈의 62~83% 크기로 재졌다 → "절반 이하" 로는 못 잡는다. 평소 대비 두 눈의 차이로 본다.
                // 고개를 돌리면 먼 쪽 눈이 작게 재지므로 정면일 때만.
                var oneEye = false
                if let ba, let bb, ba > 0, bb > 0, !s.on.contains("eyes_closed"),
                   abs(s.yaw - (base?["yaw"] ?? s.yaw)) < Levels.turnSlight {
                    let ka = a / ba, kb = b / bb
                    oneEye = min(ka, kb) <= 0.75 && max(ka, kb) - min(ka, kb) >= 0.2
                }
                if s.on.contains("eyes_closed") {
                    face.append(("eyes-closed", (s.probs["eyes_closed"] ?? 0) >= 0.8 ? "두 눈을 감음" : "두 눈을 감은 것 같음"))
                    if (s.probs["eyes_closed"] ?? 0) < 0.8 { details["eyes-closed", default: TrackerDetail()].weak = true }
                }
                else if oneEye { face.append(("eye-one", "한쪽 눈만 감은 것 같음")) }
                else if la <= 1 && lb <= 1 { face.append(("eyes-narrow", "평소보다 눈을 가늘게 뜸")) }
                // 윙크는 0.6초를 못 채우고 끝나므로 사건으로 남긴다: 한쪽만 감긴 채 2프레임 이상 · 1.5초 안에 다시 뜸
                if oneEye {
                    // 얼굴이 사라졌다 돌아왔거나 눈을 가렸던 사이(0.5초 넘게 빈 것)는 잇지 않는다
                    if oneEyeSince == nil || f.time - oneEyeLast > 0.5 { oneEyeSince = f.time; oneEyeFrames = 0 }
                    oneEyeFrames += 1
                    oneEyeLast = f.time
                } else {
                    if let w = oneEyeSince, oneEyeFrames >= 2, f.time - w <= 1.5, f.time - oneEyeLast <= 0.5, !s.on.contains("eyes_closed") {
                        events.removeAll { $0.key == "wink" }
                        events.append(("wink", "방금 한쪽 눈을 찡긋함(윙크)", f.time + 4))
                    }
                    oneEyeSince = nil
                }
                // 깜빡임 세기: 두 눈이 평소의 60% 아래로 내려갔다 올라오면 한 번
                if let ba, let bb, ba > 0, bb > 0 {
                    let open = (a / ba + b / bb) / 2 > 0.6
                    if !open && eyesWereOpen { blinkTimes.append(f.time) }
                    eyesWereOpen = open
                    blinkTimes.removeAll { f.time - $0 > 20 }
                    if blinkTimes.count >= 12 { face.append(("blink", "눈을 자주 깜빡임")) }
                }
                // 시선: 고개는 정면인데 눈동자가 평소 자리에서 옆으로 감
                if let g = r["gazeX"], let bg = base?["gazeX"], abs(g - bg) >= 0.12, la == 2, lb == 2,
                   abs(s.yaw - (base?["yaw"] ?? s.yaw)) < Levels.turnSlight {
                    face.append(("gaze", "시선이 옆을 향함"))
                }
                // 눈썹: 눈을 감으면 눈 가운데가 내려가 눈썹이 올라간 것처럼 재진다 → 눈을 뜬 때만
                if la == 2 && lb == 2 && !s.on.contains("eyes_closed"), let base {
                    let brow = ((r["browLeft"] ?? 0) + (r["browRight"] ?? 0)) / 2 - ((base["browLeft"] ?? 0) + (base["browRight"] ?? 0)) / 2
                    if brow <= -0.05 { face.append(("brow-down", "눈썹이 평소보다 내려감")) }
                    else if brow >= 0.06 { face.append(("brow-up", "눈썹이 평소보다 올라감")) }
                }
            }
            // 고개: 평소 자세와의 차이로 본다. 평소 값이 모이기 전에는 말하지 않는다
            let yaw = s.yaw - (base?["yaw"] ?? s.yaw), pitch = s.pitch - (base?["pitch"] ?? s.pitch), roll = s.roll - (base?["roll"] ?? s.roll)
            if abs(yaw) >= Levels.turnMuch { face.append(("turn-much", "고개를 옆으로 돌림")) }
            else if abs(yaw) >= Levels.turnSlight { face.append(("turn-slight", "고개를 살짝 돌림")) }
            if pitch >= Levels.nod { face.append(("head-down", "고개를 숙임")) }
            else if pitch <= -Levels.nod { face.append(("head-up", "고개를 듦")) }
            if abs(s.roll) >= 60 { bodyItems.append(("lying", "옆으로 누운 것 같음")) }
            else if abs(roll) >= Levels.tilt { face.append(("tilt", "고개를 갸웃 기울임")) }
            // 거리·위치
            let wFrac = Double(s.measure.box.width)
            if wFrac >= Levels.veryClose { face.append(("very-close", "화면에 아주 가까이 있음")) }
            // "가까이 있음" 은 영상통화의 평소 상태라 넘기지 않는다
            else if wFrac < Levels.far { face.append(("far", "화면에서 멀리 있음")) }
            let b = s.measure.box
            if b.minX < 0.02 || b.maxX > 0.98 || b.minY < 0.02 || b.maxY > 0.98 { face.append(("cut", "얼굴이 화면 밖으로 잘림")) }
            else if abs(b.midX - 0.5) > 0.28 { face.append(("edge", "화면 가장자리에 있음")) }
        }

        // ---- 손
        let shapeText = ["thumbs_up": "엄지 척", "v_sign": "브이", "hand_raised": "손바닥을 폄", "fist": "주먹을 쥠", "point": "검지를 폄",
                         "middle_finger": "가운뎃손가락만 세움(손가락 욕 모양)", "heart": "손가락 하트 모양(인 것 같음)", "ok": "오케이 모양",
                         "thumbs_down": "엄지를 아래로 내림", "pinky": "새끼손가락만 세움(약속하자는 모양)", "call": "엄지와 새끼손가락만 폄(전화 모양)",
                         "rock": "검지와 새끼손가락만 폄(락 손짓)", "gun": "엄지·검지·중지를 폄(손가락 총 모양)", "l_sign": "엄지와 검지를 직각으로 폄(L 모양)"]
        let pairText = ["heart": "두 손으로 하트 모양을 만듦", "holy": "두 손을 모음(기도·부탁하는 모양)", "timeout": "두 손으로 T 모양을 만듦(타임아웃)",
                        "xsign": "두 손·팔로 X 표시를 만듦", "frame": "두 손으로 네모 틀을 만듦(사진 찍는 시늉)"]
        let fingerName = ["엄지", "검지", "중지", "약지", "새끼"]
        let sorted = f.hands.sorted { $0.area > $1.area }.prefix(2)
        // 두 손이 같은 쪽으로 읽히면(Vision 이 헷갈림) 좌우를 말하지 않는다
        let sidesClear = sorted.count < 2 || (sorted[0].side != sorted[1].side && !sorted[0].side.isEmpty && !sorted[1].side.isEmpty)
        for (i, h) in sorted.enumerated() {
            let who = sidesClear && !h.side.isEmpty ? h.side : (i == 0 ? "손" : "다른 손")
            let id = sidesClear && !h.side.isEmpty ? h.side : "h\(i)"
            var parts: [String] = []
            var key = "hand-\(id)"
            var detail = TrackerDetail()
            var handDetail = HandDetail(shape: nil, side: sidesClear ? h.side : "", place: "", waving: false)
            if let sh = h.shape, f.stableShapes.contains(sh), let t = shapeText[sh] {
                parts.append((h.probs[sh] ?? 1) >= 0.85 ? t : t + "(것 같음)")
                key += "-" + sh
                handDetail.shape = sh
                detail.weak = (h.probs[sh] ?? 1) < 0.85
            } else if let fingers = HandRules.fingers(h.joints, f.imageSize) {
                let up = fingers.enumerated().filter { $0.element }.map { fingerName[$0.offset] }
                parts.append(up.isEmpty ? "손가락을 모두 접음" : "\(up.joined(separator: "·")) 폄")
                key += "-f" + fingers.map { $0 ? "1" : "0" }.joined()
            }
            let pl = HandRules.place(h, face: f.face?.measure.box, eyes: f.face?.measure.eyesRect, mouth: f.face?.measure.mouthRect)
            if pl.name == "얼굴 없이 손만" {
                parts.append("얼굴 없이 손만 보임")
            } else {
                parts.append(pl.touching ? "\(pl.name) 앞" : pl.name)
                if pl.dy > 0.5 { parts.append("얼굴보다 높이 듦") }
            }
            key += "-" + pl.name
            handDetail.place = pl.name
            // 움직임: 최근 손 가운데의 좌우 흔들림
            let xs = history.compactMap { fr -> Double? in
                guard let hh = fr.hands.first(where: { ($0.side.isEmpty ? "" : $0.side) == h.side }) else { return nil }
                let pts = hh.joints.compactMap { $0 }
                return pts.isEmpty ? nil : Double(pts.map(\.x).reduce(0, +) / CGFloat(pts.count))
            }
            if xs.count >= 8 {
                let range = xs.max()! - xs.min()!
                if range >= 0.06 && Self.turns(xs, 0.015) >= 2 { parts.append("흔드는 중"); key += "-wave"; handDetail.waving = true }
                else if range >= 0.08 { parts.append("움직이는 중") }
            }
            hand.append((key, "\(who): " + parts.joined(separator: ", ")))
            detail.hand = handDetail
            details[key] = detail
        }
        if sorted.count == 2 {
            let a = sorted[0].joints.compactMap { $0 }, b = sorted[1].joints.compactMap { $0 }
            let near = a.contains { p in b.contains { q in hypot(p.x - q.x, p.y - q.y) < 0.03 } }
            if let pair = HandRules.pairShape(sorted[0], sorted[1], f.imageSize), let t = pairText[pair.name] {
                hand.append(("two-" + pair.name, pair.p >= 0.85 ? t : t + "(것 같음)"))
                if pair.p < 0.85 { details["two-" + pair.name, default: TrackerDetail()].weak = true }
            } else if near { hand.append(("hands-touch", "두 손이 맞닿음")) }
        }
        // "손은 안 보임" 은 평소 상태라 넘기지 않는다 (2026-09-30 라이브: 18초째… 로 계속 붙었다)

        // ---- 몸
        if hand.count >= 2, hand.prefix(2).allSatisfy({ $0.key.hasSuffix("-머리 위") || $0.key.contains("-머리 위-") }), f.body?.armsUp != true {
            bodyItems.append(("arms-up", "두 팔을 머리 위로 올림"))
        }
        if let b = f.body {
            if b.armsUp { bodyItems.append(("arms-up", "두 팔을 머리 위로 올림")) }
            if b.shoulderTilt >= 60, !bodyItems.contains(where: { $0.key == "lying" }) { bodyItems.append(("lying", "옆으로 누운 것 같음")) }
            else if b.shoulderTilt >= 30, b.shoulderTilt < 60 { bodyItems.append(("lean", "몸을 옆으로 기울임")) }
        }
        // ---- 주변: 동물·장면
        for a in f.animals { around.append(("animal-" + a, a == "cat" ? "화면에 고양이가 보임" : a == "dog" ? "화면에 강아지가 보임" : "화면에 동물이 보임")) }
        let sceneText = ["food": "음식이 보이는 것 같음", "drink": "컵·병 같은 마실 것이 보이는 것 같음", "outdoor": "바깥인 것 같음", "car": "차 안인 것 같음",
                         "book": "책을 보고 있는 것 같음", "instrument": "악기가 보이는 것 같음", "game": "게임기가 보이는 것 같음",
                         // SigLIP2 문장 비교 (scene_words.json 의 열쇠)
                         "eating": "뭔가 먹고 있는 것 같음", "drinking": "뭔가 마시고 있는 것 같음", "outdoors": "바깥인 것 같음", "vehicle": "차 안인 것 같음",
                         "brushing": "양치하는 것 같음", "phone2": "다른 전화기를 귀에 대고 있는 것 같음", "makeup": "화장하는 것 같음",
                         // 실제 사진으로 학습한 분류기만 있는 낱말 (scene_words.json 의 heads)
                         "headphones": "헤드폰을 쓰고 있는 것 같음", "cooking": "요리하는 중인 것 같음", "smoking": "담배를 피우는 것 같음",
                         "instrument2": "악기(기타 등)를 들고 있는 것 같음", "game2": "게임기를 잡고 있는 것 같음"]
        if f.scene.contains("pet"), f.animals.isEmpty { around.append(("animal-pet", "반려동물과 함께 있는 것 같음")) }
        // 실제 사진으로 학습한 분류기들은 "그 물건·장면이 보이는 화면" 에도 켜진다(접시만 찍힌 사진, 맥주잔, 밖에서 찍은 차, 누운 개).
        // 사람이 안 보이면 먹고 있다고 하지 않고 보인다고만 하고, 양치·차 안·누움·화장·전화는 말하지 않는다
        let personVisible = f.face != nil || !f.hands.isEmpty
        if f.scene.contains("lying"), f.face != nil, !bodyItems.contains(where: { $0.key == "lying" }) { bodyItems.append(("lying", "누워 있는 것 같음")) }
        for k in f.scene {
            if !personVisible, ["vehicle", "brushing", "makeup", "phone2", "headphones", "cooking", "smoking"].contains(k) { continue }
            var key = !personVisible && k == "eating" ? "food" : !personVisible && k == "drinking" ? "drink" : k
            if personVisible, k == "instrument" || k == "game" { key = k + "2" }     // 사람이 있으면 "들고 있는", 없으면 "보이는"
            if let t = sceneText[key] { around.append(("scene-" + key, t)) }
        }

        // ---- 머리 움직임: 출발 자세 → 충분히 움직임 → 출발 자세로 복귀한 한 번의 동작.
        // 얼굴 추적이 끊겼거나 다른 얼굴이 들어오면 앞뒤 궤적을 연결하지 않는다.
        let headFrames = history.reversed().prefix(while: { $0.face != nil && $0.faceCount == 1 }).reversed()
        let poses = headFrames.compactMap { fr -> HeadPoseSample? in
            guard let face = fr.face else { return nil }
            return HeadPoseSample(time: fr.time, yaw: face.yaw, pitch: face.pitch)
        }
        if f.time - lastHeadMotionAt >= 2.0, let motion = Self.headMotion(poses) {
            let text = motion == "nod" ? "방금 고개를 끄덕임" : "방금 고개를 좌우로 저음"
            events.append((motion, text, f.time + 2.0))
            lastHeadMotionAt = f.time
        }

        // ---- 지속 시간과 변화
        events.removeAll { $0.until < f.time }
        if let gap = eventGaps["returned"] {
            if events.contains(where: { $0.key == "returned" }) { details["returned", default: TrackerDetail()].gapSeconds = gap }
            else { eventGaps["returned"] = nil }
        }
        let eventItems = events.map { (key: $0.key, text: $0.text) }
        var groups: [(String, [(key: String, text: String)])] = []
        var keptNow = Set<String>()
        for (name, items) in [("얼굴", face), ("손", hand), ("몸", bodyItems), ("움직임", move), ("소리", f.sounds), ("주변", around),
                              ("폰", f.device), ("방금", eventItems), ("화면", scene)] {
            var kept: [(key: String, text: String)] = []
            let instant = name == "소리" || name == "방금"     // 짧은 것들. 이미 몇 초 붙들어 두므로 기다리지 않는다
            let slow = name == "주변" || name == "폰"          // 1초에 한 번 재는 것. 2초는 이어져야 한다
            for it in items {
                // 끊김 허용치. 통화 중에는 한 장 처리가 0.3초를 넘어 분석 간격이 상한(0.5초)에 닿는다 —
                // 허용치가 0.5초면 매 프레임 '끊김'으로 보고 since 를 되돌려 0.6초 유지를 영영 못 채운다.
                if since[it.key] == nil || f.time - (lastSeen[it.key] ?? 0) > (slow ? 2.5 : 0.8) { since[it.key] = f.time }
                lastSeen[it.key] = f.time
                let d = f.time - (since[it.key] ?? f.time)
                guard instant || d >= (slow ? 2.0 : steady) else { continue }
                keptNow.insert(it.key)
                var text = d >= 2 && name != "방금" ? "\(it.text)(\(Int(d))초째)" : it.text
                // 같은 일이 되풀이되면 몇 번째인지 붙인다
                if let c = Self.countable.first(where: { it.key.contains($0) }) {
                    if !keptBefore.contains(it.key), f.time - (occurrences[c]?.last ?? -100) > 5 { occurrences[c, default: []].append(f.time) }
                    occurrences[c]?.removeAll { f.time - $0 > 300 }
                    if let n = occurrences[c]?.count, n >= 2 {
                        text += " — 최근 5분에 \(n)번째"
                        details[it.key, default: TrackerDetail()].count = n
                    }
                }
                kept.append((it.key, text))
            }
            if !kept.isEmpty { groups.append((name, kept)) }
        }
        keptBefore = keptNow
        let key = groups.flatMap { $0.1.map(\.key) }.sorted().joined(separator: "|")
        let changed = key != lastKey
        if changed {
            lastKey = key
            log.append(String(format: "%.0fs  ", f.time) + Self.text(groups, oneLine: true))
            if log.count > 4 { log.removeFirst() }
        }
        return (groups, changed)
    }

    /// (앱 이식에서 추가) 이 열쇠가 지금 몇 초째 이어지고 있나. 모르는 열쇠는 0.
    func seconds(of key: String, at t: Double) -> Double {
        since[key].map { max(0, t - $0) } ?? 0
    }

    static func text(_ groups: [(String, [(key: String, text: String)])], oneLine: Bool = false) -> String {
        if groups.isEmpty { return "(특이 사항 없음)" }
        return groups.map { "[\($0.0)] " + $0.1.map(\.text).joined(separator: " · ") }.joined(separator: oneLine ? "  " : "\n")
    }

    /// 값이 방향을 바꾼 횟수. step 보다 작은 떨림은 세지 않는다.
    static func turns(_ v: [Double], _ step: Double) -> Int {
        var count = 0, dir = 0, anchor = v[0]
        for x in v.dropFirst() {
            if dir >= 0 && x < anchor - step { count += dir != 0 ? 1 : 0; dir = -1; anchor = x }
            else if dir <= 0 && x > anchor + step { count += dir != 0 ? 1 : 0; dir = 1; anchor = x }
            else if (dir > 0 && x > anchor) || (dir < 0 && x < anchor) { anchor = x }
        }
        return count
    }

    struct HeadPoseSample {
        var time: Double
        var yaw: Double
        var pitch: Double
    }

    /// 한 장의 자세가 아닌 연속 궤적을 분류한다. 영상 정답셋 검증 전의 보수적인 규칙.
    static func headMotion(_ samples: [HeadPoseSample]) -> String? {
        guard samples.count >= 7, let first = samples.first, let last = samples.last,
              last.time - first.time >= 0.5, last.time - first.time <= 1.6 else { return nil }
        for i in 1..<samples.count {
            if samples[i].time - samples[i - 1].time > 0.3 || samples[i].time <= samples[i - 1].time { return nil }
        }
        func smooth(_ values: [Double]) -> [Double] {
            values.indices.map { i in
                let lo = max(0, i - 1), hi = min(values.count - 1, i + 1)
                return values[lo...hi].reduce(0, +) / Double(hi - lo + 1)
            }
        }
        let yaw = smooth(samples.map(\.yaw)), pitch = smooth(samples.map(\.pitch))
        func cycle(_ main: [Double], other: [Double], threshold: Double) -> Bool {
            let origin = (main[0] + main[1]) / 2
            guard let peak = main.indices.max(by: { abs(main[$0] - origin) < abs(main[$1] - origin) }),
                  peak >= 2, peak <= main.count - 3 else { return false }
            let amplitude = abs(main[peak] - origin)
            guard amplitude >= threshold,
                  abs(main.last! - origin) <= amplitude * 0.4,
                  samples[peak].time - first.time >= 0.15,
                  last.time - samples[peak].time >= 0.15 else { return false }
            // 한쪽으로 돌린 자세를 잠시 유지했다 돌아오면 왕복 궤적이 같아도 흔들기가 아니다.
            let nearPeak = main.indices.filter { abs(main[$0] - origin) >= amplitude * 0.8 }
            if let start = nearPeak.first, let end = nearPeak.last,
               samples[end].time - samples[start].time >= 0.25 { return false }
            let otherRange = other.max()! - other.min()!
            return otherRange <= amplitude * 0.8
        }
        if cycle(pitch, other: yaw, threshold: 10) { return "nod" }
        if cycle(yaw, other: pitch, threshold: 14) { return "shake" }
        return nil
    }
}
