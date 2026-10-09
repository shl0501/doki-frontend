// 한 프레임을 읽는다.
// 앱 이식본: ondevice-observation-handoff/tools/vision-poc/Engine.swift (2026-10-09). 바꾼 것: 모델 경로를 ObservationModelFiles 로 받음, nonisolated.
// 계산은 원본과 같아야 한다 — 학습 도구와 다르게 계산하면 분류기가 틀어진다.
// 학습 도구(face_features, face_embed)와 같은 계산이어야 한다: 얼굴 상자 요청 → 그 상자를 얼굴 점 요청에 넘김.
//
// 매 프레임: 얼굴 점·얼굴 상자·손 관절·표정 분류기·밝기
// 느린 것은 드물게: SigLIP2 임베딩·몸 관절(3프레임마다), 동물·장면(10프레임마다 = 1초에 한 번). full 이면 전부 돌린다(사진 점검용).
//
// 표정 분류기는 둘 중 하나:
//   SigLIP2 모델과 face_model_siglip.json 이 있으면 → 윤곽점 분류기 + SigLIP2 분류기의 평균 (찡그림 76 → 90%)
//   없으면 → 윤곽점 분류기 + Apple 특징 벡터 분류기의 평균 (face_model_final.json, 용량 0)
import CoreImage
import Foundation
import Vision

nonisolated struct Reading {
    var face = false
    var probs: [String: Double] = [:]
    var measure: FaceMeasure?
    var ms = 0.0
    var input: [Double] = []
    var print: [Double]? = nil
    var hands: [Hand] = []
    var pose = (yaw: 0.0, pitch: 0.0, roll: 0.0)   // 얼굴 상자 요청(revision 3)의 연속값, 도
    var faceCount = 0
    var brightness = 128.0
    var size = CGSize.zero
    var eyesCovered = false
    var mouthCovered = false
    var animals: [String] = []      // "cat" · "dog"
    var scene: [String] = []        // Engine.sceneWords 의 열쇠
    var body: BodyState?
    var tongue: Double?             // 혀 내밀기 확률 (tongue_model.json 이 있을 때)
    var stages: [String: Double] = [:]   // 단계별 걸린 시간(ms). 어디가 무거운지 볼 때
}

nonisolated final class Engine {
    let classifier: FinalClassifier
    let siglip: SigLIPEncoder?
    let tongueHead: PrintHead?          // SigLIP2 가 있을 때만 쓴다
    let sceneTable: SceneTable?         // 화면 전체를 문장과 비교하는 표 (scene_words.json). SigLIP2 가 있을 때만
    private var lastEmbedding: [Double]?
    private var embeddingFrame = -100
    let coverJoints = 3
    private let ciContext = CIContext(options: [.workingColorSpace: NSNull()])
    private let ciDetector = CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
    private var frame = 0
    private var lastAnimals: [String] = []
    private var lastScene: [String] = []
    private var lastBody: BodyState?
    private var lastFlags = (smile: false, left: false, right: false)   // CIDetector 결과 (3프레임마다 새로)
    private var flagsFrame = -100

    /// Apple 장면 라벨(1,303개) 중 쓰는 것 → 열쇠. 생김새(안경·모자 등)와 사는 곳을 짐작하게 하는 것(침실 등)은 넣지 않는다.
    static let sceneWords: [String: String] = {
        var m: [String: String] = [:]
        func add(_ ids: [String], _ key: String) { for i in ids { m[i] = key } }
        add(["food", "meat", "pizza", "rice", "bread", "dessert", "cake", "noodles", "seafood", "steak", "hotdog", "pancake", "ice_cream",
             "frozen_dessert", "fruit", "chopsticks", "fork", "spoon", "salad", "sandwich", "soup", "sushi", "burger"], "food")
        add(["drink", "cup", "mug", "coffee", "tea_drink", "drinking_glass", "bottle", "beer", "wine", "red_wine", "white_wine",
             "bubble_tea", "straw_drinking", "sparkling_wine"], "drink")
        add(["outdoor", "sky", "blue_sky", "street", "park", "beach", "mountain"], "outdoor")
        add(["car_seat"], "car")
        add(["book", "bookshelf"], "book")
        add(["guitar", "piano", "microphone", "saxophone", "trumpet", "xylophone"], "instrument")
        add(["gamepad", "videogame"], "game")
        return m
    }()

    /// 모델 파일 위치는 `ObservationModelFiles` 가 정한다. 재학습한 파일로 바꿀 때는 그쪽 이름 한 줄만 고친다.
    init?(files: ObservationModelFiles) {
        let encoder = files.siglip.flatMap { SigLIPEncoder(modelURL: $0) }
        if let encoder, let path = files.faceSigLIP?.path, let c = FinalClassifier(path: path) {
            classifier = c
            siglip = encoder
            tongueHead = files.tongue.flatMap { PrintHead(path: $0.path) }
            sceneTable = files.scene.flatMap { SceneTable(path: $0.path) }
        } else if let path = files.faceFinal?.path, let c = FinalClassifier(path: path) {
            classifier = c
            siglip = nil
            tongueHead = nil
            sceneTable = nil
        } else {
            return nil
        }
        HandRules.classifier = files.hand.flatMap { HandClassifier(path: $0.path) }
        HandRules.pairClassifier = files.handPair.flatMap { HandClassifier(path: $0.path) }
    }

    func analyze(_ ci: CIImage, full: Bool = false) -> Reading {
        let t = DispatchTime.now().uptimeNanoseconds
        frame += 1
        var mark = t
        var stages: [String: Double] = [:]
        func lap(_ name: String) {
            let now = DispatchTime.now().uptimeNanoseconds
            stages[name, default: 0] += Double(now - mark) / 1_000_000
            mark = now
        }
        let request = FaceFeatures.request(), boxes = VNDetectFaceRectanglesRequest()
        boxes.revision = VNDetectFaceRectanglesRequestRevision3
        // 얼굴 상자를 먼저 찾아 얼굴 점 요청에 넘긴다 (얼굴을 두 번 찾지 않는다: iPhone 에서 21ms → 약 4ms).
        // 학습 도구 face_features 도 같은 순서다. 순서를 바꾸면 점 위치가 달라져 분류기가 틀어진다.
        try? VNImageRequestHandler(ciImage: ci, options: [:]).perform([boxes])
        lap("얼굴 상자")
        request.inputFaceObservations = boxes.results
        try? VNImageRequestHandler(ciImage: ci, options: [:]).perform([request])
        lap("얼굴 점")
        var r = Reading()
        r.size = ci.extent.size
        r.faceCount = boxes.results?.count ?? 0
        if let b = FaceFeatures.largest(boxes.results ?? []) {
            let deg = { (v: NSNumber?) in (v?.doubleValue ?? 0) * 180 / .pi }
            r.pose = (deg(b.yaw), deg(b.pitch), deg(b.roll))
        }
        if let avg = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])?.outputImage {
            var px = [UInt8](repeating: 0, count: 4)
            ciContext.render(avg, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
            r.brightness = 0.299 * Double(px[0]) + 0.587 * Double(px[1]) + 0.114 * Double(px[2])
        }
        lap("밝기")
        let handReq = HandRules.request()
        try? VNImageRequestHandler(ciImage: ci, options: [:]).perform([handReq])
        r.hands = HandRules.hands(handReq.results ?? [], imageSize: ci.extent.size)
        lap("손")

        if let f = FaceFeatures.largest(request.results ?? []), let m = FaceFeatures.measure(f, imageSize: ci.extent.size) {
            // CIDetector 는 무겁다(iPhone 13 mini 에서 한 번에 약 45ms, 얼굴 조각만 넣어도 안 빨라진다). 10프레임(1초)마다만 돌리고 그 사이에는 앞의 답을 쓴다
            if full || frame - flagsFrame >= 10 {
                let cf = (ciDetector?.features(in: ci, options: [CIDetectorSmile: true, CIDetectorEyeBlink: true]) ?? [])
                    .compactMap { $0 as? CIFaceFeature }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
                lastFlags = (cf?.hasSmile ?? false, cf?.leftEyeClosed ?? false, cf?.rightEyeClosed ?? false)
                flagsFrame = frame
            }
            lap("CI 웃음·눈")
            r.face = true
            r.measure = m
            let landmarks = WordClassifier.input(m, smile: lastFlags.smile, leftClosed: lastFlags.left, rightClosed: lastFlags.right)
            let faceBox = FaceFeatures.largest(boxes.results ?? [])?.boundingBox
            var second: [Double]?
            if let siglip {
                // 임베딩은 3프레임마다 새로 뽑고 그 사이에는 앞의 것을 쓴다
                if full || frame - embeddingFrame >= 3 || lastEmbedding == nil, let faceBox {
                    lastEmbedding = siglip.embed(ci, rect: SigLIPEncoder.faceRect(faceBox, in: ci.extent))
                    embeddingFrame = frame
                }
                second = lastEmbedding
                // 입이 화면 밖으로 잘린 얼굴에는 혀를 묻지 않는다 (입술만 걸친 클로즈업을 99% 로 헛짚었다, 골든 485)
                let mouthInside = m.mouthSquarePx.intersection(ci.extent).width * m.mouthSquarePx.intersection(ci.extent).height
                    >= m.mouthSquarePx.width * m.mouthSquarePx.height * 0.9
                if let head = tongueHead, let e = lastEmbedding, mouthInside { r.tongue = head.score(e) }
            } else {
                second = faceBox.flatMap { FinalClassifier.featurePrint(ci, face: $0) }
            }
            lap("SigLIP 얼굴")
            r.probs = classifier.predict(landmarks: landmarks, print: second)
            r.input = landmarks
            r.print = second
            r.eyesCovered = HandRules.covering(r.hands, m.eyesRect) >= coverJoints
            r.mouthCovered = HandRules.covering(r.hands, m.mouthRect) >= coverJoints
            if r.mouthCovered { r.tongue = nil }
        } else {
            lastEmbedding = nil
            flagsFrame = -100
        }

        lap("분류기")
        // 몸 관절: 3프레임마다
        if full || frame % 3 == 0 {
            let bodyReq = VNDetectHumanBodyPoseRequest()
            try? VNImageRequestHandler(ciImage: ci, options: [:]).perform([bodyReq])
            lastBody = Self.body(bodyReq.results?.first)
        }
        r.body = lastBody
        lap("몸")

        // 동물·장면: 10프레임마다
        if full || frame % 10 == 0 {
            let animals = VNRecognizeAnimalsRequest(), scene = VNClassifyImageRequest()
            try? VNImageRequestHandler(ciImage: ci, options: [:]).perform(sceneTable == nil ? [animals, scene] : [animals])
            lastAnimals = Array(Set((animals.results ?? []).flatMap { $0.labels.filter { $0.confidence >= 0.5 }.map { $0.identifier.lowercased() } })).sorted()
            if let table = sceneTable, let siglip, let e = siglip.embed(ci, rect: ci.extent) {
                // SigLIP2: 화면 전체를 문장과 비교 (Apple 장면 분류는 컵으로 마시는 장면을 0/10 잡았다)
                lastScene = table.words(e)
            } else {
                var keys = Set<String>()
                for c in scene.results ?? [] where c.confidence >= 0.6 {
                    if let k = Self.sceneWords[c.identifier] { keys.insert(k) }
                }
                lastScene = keys.sorted()
            }
        }
        r.animals = lastAnimals
        r.scene = lastScene
        lap("동물·상황")
        r.stages = stages

        r.ms = Double(DispatchTime.now().uptimeNanoseconds - t) / 1_000_000
        return r
    }

    static func body(_ obs: VNHumanBodyPoseObservation?) -> BodyState? {
        guard let obs, let p = try? obs.recognizedPoints(.all) else { return nil }
        func pt(_ j: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let v = p[j], v.confidence >= 0.3 else { return nil }
            return v.location
        }
        var s = BodyState()
        if let lw = pt(.leftWrist), let rw = pt(.rightWrist), let nose = pt(.nose) {
            s.armsUp = lw.y > nose.y && rw.y > nose.y      // Vision 좌표는 위가 +
        }
        if let ls = pt(.leftShoulder), let rs = pt(.rightShoulder) {
            let dx = Double(abs(ls.x - rs.x)), dy = Double(abs(ls.y - rs.y))
            s.shoulderTilt = atan2(dy, max(dx, 1e-6)) * 180 / .pi
        } else if !s.armsUp {
            return nil
        }
        return s
    }

    func onWords(_ p: [String: Double]) -> [String] {
        classifier.words.filter { (p[$0] ?? 0) >= classifier.threshold($0) }
    }

    /// 표정 낱말 (손에 가려 믿을 수 없는 것은 뺀다)
    func faceWords(_ r: Reading, _ p: [String: Double]) -> [String] {
        var out = r.face ? onWords(p) : []
        if r.eyesCovered { out.removeAll { $0 == "eyes_closed" || $0 == "frown" } }
        if r.mouthCovered { out.removeAll { $0 == "smile" || $0 == "mouth_open" } }
        return out
    }
}

nonisolated extension FrameState {
    /// 한 프레임의 읽기 결과 → 관찰 추적기에 넣을 모양. smooth 는 부드럽게 섞은 표정 확률, shapes 는 굳은 손 모양.
    static func make(time: Double, reading r: Reading, engine: Engine, smooth: [String: Double], shapes: [String]) -> FrameState {
        let on = engine.faceWords(r, smooth)
        let face = r.measure.map { FaceState(measure: $0, probs: smooth, on: on, yaw: r.pose.yaw, pitch: r.pose.pitch, roll: r.pose.roll,
                                             eyesCovered: r.eyesCovered, mouthCovered: r.mouthCovered) }
        var f = FrameState(time: time, face: r.face ? face : nil, faceCount: r.faceCount, hands: r.hands, stableShapes: shapes,
                           brightness: r.brightness, imageSize: r.size)
        f.animals = r.animals
        f.scene = r.scene
        f.body = r.body
        f.tongue = r.tongue
        f.tongueThreshold = engine.tongueHead?.threshold ?? 0.5
        return f
    }
}

/// SigLIP2 임베딩 위에 얹은 예/아니오 분류기 하나 (예: 혀 내밀기). siglip_heads_train.py 가 만든다.
nonisolated struct PrintHead {
    struct File: Decodable {
        let word: String
        let threshold: Double
        let region: String          // "siglip"
        let mean: [Double]; let std: [Double]; let w: [Double]; let b: Double
    }
    let file: File
    var word: String { file.word }
    var threshold: Double { file.threshold }

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path), let f = try? JSONDecoder().decode(File.self, from: data),
              f.region == "siglip" else { return nil }
        file = f
    }

    func score(_ x: [Double]) -> Double? {
        guard x.count == file.w.count else { return nil }
        var s = file.b
        for i in 0..<x.count { s += (x[i] - file.mean[i]) / file.std[i] * file.w[i] }
        return 1 / (1 + exp(-s))
    }
}

/// 화면 전체의 SigLIP2 임베딩을 문장 임베딩과 비교한다 (학습 없음). scene_words.py 가 만든 표.
/// 점수 = sigmoid(scale · cos + bias). 절대값이 작게 나오는 모델이라 문턱도 작다(3%).
/// 합성 사진에서: 먹는 중 10/10 · 마시는 중 8/10 · 반려동물 14/16, 다른 묶음 193장에서 헛짚음 0 (문턱을 같은 사진으로 골랐다).
nonisolated struct SceneTable {
    struct Head: Decodable { let mean: [Double]; let std: [Double]; let w: [Double]; let b: Double; let threshold: Double }
    struct File: Decodable {
        let scale: Double; let bias: Double
        let words: [String: [Double]]            // 낱말 → 문장 임베딩 (학습 없는 비교)
        let thresholds: [String: Double]?
        let heads: [String: Head]?               // 낱말 → 실제 사진으로 학습한 분류기. 있으면 문장 비교 대신 이것을 쓴다
    }
    let file: File
    static let threshold = 0.03      // 낱말별 문턱이 없을 때

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path), let f = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        file = f
    }

    func words(_ e: [Double]) -> [String] {
        // 문장 비교 낱말 + 분류기만 있는 낱말(헤드폰·요리·담배 …)
        Set(file.words.keys).union(file.heads?.keys.map { $0 } ?? []).compactMap { key -> String? in
            if let h = file.heads?[key], h.w.count == e.count {
                // 문장 비교는 합성 사진에서는 잘 됐지만 실제 사진에서는 먹는 중 10% 였다. 실제 사진으로 학습한 분류기는 93%
                var s = h.b
                for i in 0..<e.count { s += (e[i] - h.mean[i]) / h.std[i] * h.w[i] }
                return 1 / (1 + exp(-s)) >= h.threshold ? key : nil
            }
            guard let t = file.words[key], t.count == e.count else { return nil }
            var cos = 0.0
            for i in 0..<e.count { cos += e[i] * t[i] }
            return 1 / (1 + exp(-(file.scale * cos + file.bias))) >= (file.thresholds?[key] ?? Self.threshold) ? key : nil
        }.sorted()
    }
}
