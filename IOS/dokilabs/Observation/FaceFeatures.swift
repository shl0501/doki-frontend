// 앱 이식본: ondevice-observation-handoff/tools/vision-poc/FaceFeatures.swift (2026-10-09). 타입에 nonisolated 만 붙였다(분석 큐에서 돈다).
// Apple Vision 얼굴 윤곽점 → 분류기에 넣을 숫자.
// **학습할 때와 카메라로 볼 때 이 파일 하나를 같이 쓴다.** 둘이 다른 계산을 하면 분류기가 엉뚱한 답을 낸다.
//
// 하는 일
//   1. 윤곽점 76개를 사진의 픽셀 좌표로 바꾼다
//   2. 두 눈을 이은 선이 수평이 되게 돌리고, 두 눈 사이 거리가 1 이 되게 줄인다
//      → 얼굴이 크든 작든, 고개를 기울였든 같은 표정은 같은 숫자가 된다
//   3. 돌린 좌표 152개 + 뜻이 분명한 비율 몇 개를 한 줄로 늘어놓는다
import CoreGraphics
import CoreImage
import Foundation
import Vision

nonisolated struct FaceMeasure {
    var features: [Double]      // 분류기 입력
    var ratios: [String: Double]   // 사람이 읽을 비율 (화면 표시용)
    var box: CGRect             // 얼굴 상자 (Vision 좌표: 0~1, 아래가 0)
    var yaw: Double, roll: Double
    var points: [CGPoint]       // 사진 기준 0~1, 아래가 0. 화면에 점을 찍을 때 쓴다
    var eyesRect: CGRect = .zero    // 두 눈과 눈썹을 덮는 영역 (Vision 좌표). 손이 가리는지 볼 때 쓴다
    var mouthRect: CGRect = .zero   // 입 영역
    var mouthSquarePx: CGRect = .zero   // 입 조각(픽셀, 아래가 0). 혀 분류기에 넣을 자리. face_regions 의 mouth 와 같다
}

nonisolated enum FaceFeatures {
    static let pointCount = 76
    static let ratioNames = ["mouthGap", "mouthHeight", "mouthWidth", "cornerLift", "eyeOpenLeft", "eyeOpenRight",
                             "browLeft", "browRight", "browGap", "noseToLip"]

    static func request() -> VNDetectFaceLandmarksRequest {
        let r = VNDetectFaceLandmarksRequest()
        r.revision = VNDetectFaceLandmarksRequestRevision3
        r.constellation = .constellation76Points
        return r
    }

    static func largest(_ faces: [VNFaceObservation]) -> VNFaceObservation? {
        faces.max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }
    }

    static func measure(_ face: VNFaceObservation, imageSize: CGSize) -> FaceMeasure? {
        guard let lm = face.landmarks, let all = lm.allPoints, all.pointCount == pointCount,
              let le = lm.leftEye, let re = lm.rightEye, let outer = lm.outerLips, let inner = lm.innerLips,
              let lb = lm.leftEyebrow, let rb = lm.rightEyebrow, let nose = lm.nose else { return nil }
        let h = Double(imageSize.height)
        // 위가 0 이 되게 뒤집은 픽셀 좌표
        func px(_ r: VNFaceLandmarkRegion2D) -> [(Double, Double)] {
            r.pointsInImage(imageSize: imageSize).map { (Double($0.x), h - Double($0.y)) }
        }
        func mean(_ p: [(Double, Double)]) -> (Double, Double) {
            (p.map(\.0).reduce(0, +) / Double(p.count), p.map(\.1).reduce(0, +) / Double(p.count))
        }
        let l = mean(px(le)), r = mean(px(re))
        // 사진에서 왼쪽에 있는 눈을 a 로 둔다. 거울처럼 뒤집힌 화면이 와도 같은 쪽이 같은 자리에 온다.
        let (a, b) = l.0 <= r.0 ? (l, r) : (r, l)
        let dx = b.0 - a.0, dy = b.1 - a.1
        let iod = (dx * dx + dy * dy).squareRoot()
        guard iod > 4 else { return nil }     // 눈 사이가 4픽셀도 안 되면 읽을 수 없다
        let cx = (a.0 + b.0) / 2, cy = (a.1 + b.1) / 2
        let cosv = dx / iod, sinv = dy / iod
        func align(_ p: (Double, Double)) -> (Double, Double) {
            let x = p.0 - cx, y = p.1 - cy
            return ((x * cosv + y * sinv) / iod, (-x * sinv + y * cosv) / iod)
        }
        func aligned(_ r: VNFaceLandmarkRegion2D) -> [(Double, Double)] { px(r).map(align) }
        func span(_ p: [(Double, Double)]) -> (w: Double, h: Double) {
            (p.map(\.0).max()! - p.map(\.0).min()!, p.map(\.1).max()! - p.map(\.1).min()!)
        }

        let pts = aligned(all)
        let o = aligned(outer), i = aligned(inner)
        let eyeL = aligned(l.0 <= r.0 ? le : re), eyeR = aligned(l.0 <= r.0 ? re : le)
        let browL = aligned(l.0 <= r.0 ? lb : rb), browR = aligned(l.0 <= r.0 ? rb : lb)
        let os = span(o), isp = span(i)
        let left = o.min { $0.0 < $1.0 }!, right = o.max { $0.0 < $1.0 }!
        let lipCenter = mean(o)
        let ratios: [Double] = [
            isp.h / max(os.w, 1e-6),                       // mouthGap     입 안쪽 높이 ÷ 입 너비
            os.h / max(os.w, 1e-6),                        // mouthHeight  입 바깥 높이 ÷ 입 너비
            os.w,                                          // mouthWidth   입 너비 (눈 사이 거리 = 1)
            lipCenter.1 - (left.1 + right.1) / 2,          // cornerLift   입꼬리가 입 가운데보다 얼마나 위인가
            span(eyeL).h / max(span(eyeL).w, 1e-6),        // eyeOpenLeft  눈 높이 ÷ 눈 너비
            span(eyeR).h / max(span(eyeR).w, 1e-6),        // eyeOpenRight
            mean(eyeL).1 - mean(browL).1,                  // browLeft     눈썹이 눈보다 얼마나 위인가
            mean(eyeR).1 - mean(browR).1,                  // browRight
            mean(browR).0 - mean(browL).0,                 // browGap      두 눈썹 사이
            lipCenter.1 - mean(aligned(nose)).1,           // noseToLip    코에서 입까지
        ]
        var features = pts.flatMap { [$0.0, $0.1] }
        features += ratios
        let b0 = face.boundingBox
        let shown = all.normalizedPoints.map {
            CGPoint(x: b0.minX + $0.x * b0.width, y: b0.minY + $0.y * b0.height)
        }
        func area(_ regions: [VNFaceLandmarkRegion2D], grow: CGFloat) -> CGRect {
            let pts = regions.flatMap { $0.pointsInImage(imageSize: imageSize) }
                .map { CGPoint(x: $0.x / imageSize.width, y: $0.y / imageSize.height) }
            let xs = pts.map(\.x), ys = pts.map(\.y)
            let r = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            let g = max(r.width, r.height) * grow
            return r.insetBy(dx: -g, dy: -g)
        }
        var out = FaceMeasure(features: features, ratios: Dictionary(uniqueKeysWithValues: zip(ratioNames, ratios)),
                              box: b0, yaw: (face.yaw?.doubleValue ?? 0) * 180 / .pi,
                              roll: (face.roll?.doubleValue ?? 0) * 180 / .pi, points: shown)
        // 입 조각: 입 가운데, 한 변 = max(입 너비 × 1.8, 눈 사이 거리 × 1.2)
        func boxCenter(_ r: VNFaceLandmarkRegion2D) -> (CGPoint, CGFloat) {
            let p = r.pointsInImage(imageSize: imageSize)
            let xs = p.map(\.x), ys = p.map(\.y)
            return (CGPoint(x: (xs.min()! + xs.max()!) / 2, y: (ys.min()! + ys.max()!) / 2), xs.max()! - xs.min()!)
        }
        let (lc, lw) = boxCenter(le), (rc, rw) = boxCenter(re), (mc, mw) = boxCenter(outer)
        let side = max(mw * 1.8, hypot(rc.x - lc.x, rc.y - lc.y) * 1.2)
        out.mouthSquarePx = CGRect(x: mc.x - side / 2, y: mc.y - side / 2, width: side, height: side)
        // 시선: 눈동자가 눈 안에서 어디 있나 (0 = 화면 왼쪽 끝, 1 = 오른쪽 끝). 분류기 입력에는 넣지 않는다
        if let lp = lm.leftPupil?.pointsInImage(imageSize: imageSize).first, let rp = lm.rightPupil?.pointsInImage(imageSize: imageSize).first,
           lw > 1, rw > 1 {
            let gl = Double((lp.x - (lc.x - lw / 2)) / lw), gr = Double((rp.x - (rc.x - rw / 2)) / rw)
            out.ratios["gazeX"] = (gl + gr) / 2
        }
        out.eyesRect = area([le, re, lb, rb], grow: 0.15)
        out.mouthRect = area([outer], grow: 0.25)
        return out
    }
}

/// 학습한 분류기. 가중치는 face_model.json 에서 읽는다. 계산은 곱셈과 덧셈뿐이다.
nonisolated struct FaceClassifier {
    struct Layer: Decodable { let w: [[Double]]; let b: [Double] }
    struct File: Decodable { let classes: [String]; let mean: [Double]; let std: [Double]; let layers: [Layer] }
    let file: File
    var classes: [String] { file.classes }

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        file = f
    }

    /// 클래스마다의 확률 (합이 1)
    func predict(_ features: [Double]) -> [Double] {
        var x = zip(features, zip(file.mean, file.std)).map { ($0 - $1.0) / $1.1 }
        for (k, layer) in file.layers.enumerated() {
            var y = layer.b
            for (j, row) in layer.w.enumerated() {
                var s = 0.0
                for (v, wv) in zip(x, row) { s += v * wv }
                y[j] += s
            }
            x = k < file.layers.count - 1 ? y.map { max(0, $0) } : y
        }
        let m = x.max() ?? 0
        let e = x.map { exp($0 - m) }
        let sum = e.reduce(0, +)
        return e.map { $0 / sum }
    }
}

/// 낱말마다 예/아니오를 따로 내는 분류기 (face_model_multi.json).
/// 입력은 FaceFeatures 162개 + 고개 각도 2개 + CIDetector 3개. 학습(face_multi.py)과 같은 차례여야 한다.
nonisolated struct WordClassifier {
    struct Head: Decodable { let w: [Double]; let b: Double; let threshold: Double }
    struct File: Decodable { let words: [String]; let mean: [Double]; let std: [Double]; let heads: [String: Head] }
    let file: File
    var words: [String] { file.words }

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        file = f
    }

    static func input(_ m: FaceMeasure, smile: Bool, leftClosed: Bool, rightClosed: Bool) -> [Double] {
        m.features + [m.yaw / 45, m.roll / 45, smile ? 1 : 0, leftClosed ? 1 : 0, rightClosed ? 1 : 0]
    }

    /// 낱말 → 확률 (0~1, 낱말마다 따로)
    func predict(_ x: [Double]) -> [String: Double] {
        let z = zip(x, zip(file.mean, file.std)).map { ($0 - $1.0) / $1.1 }
        var out: [String: Double] = [:]
        for w in words {
            guard let h = file.heads[w] else { continue }
            var s = h.b
            for (v, c) in zip(z, h.w) { s += v * c }
            out[w] = 1 / (1 + exp(-s))
        }
        return out
    }

    func threshold(_ w: String) -> Double { file.heads[w]?.threshold ?? 0.5 }
}

/// 최종 분류기 (face_model_final.json): 윤곽점 분류기와 특징 벡터 분류기의 확률 평균.
nonisolated struct FinalClassifier {
    struct Head: Decodable { let w: [Double]; let b: Double }
    struct Part: Decodable { let mean: [Double]; let std: [Double]; let heads: [String: Head] }
    struct File: Decodable { let words: [String]; let thresholds: [String: Double]; let landmarks: Part; let print: Part }
    let file: File
    var words: [String] { file.words }

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        file = f
    }

    private static func run(_ part: Part, _ x: [Double], _ w: String) -> Double? {
        guard let h = part.heads[w] else { return nil }
        var s = h.b
        for (i, v) in x.enumerated() where i < h.w.count { s += (v - part.mean[i]) / part.std[i] * h.w[i] }
        return 1 / (1 + exp(-s))
    }

    /// 특징 벡터가 없으면(얼굴 상자를 못 얻었으면) 윤곽점 분류기만 쓴다.
    func predict(landmarks: [Double], print: [Double]?) -> [String: Double] {
        var out: [String: Double] = [:]
        for w in words {
            let a = Self.run(file.landmarks, landmarks, w) ?? 0
            out[w] = print.flatMap { Self.run(file.print, $0, w) }.map { (a + $0) / 2 } ?? a
        }
        return out
    }

    func threshold(_ w: String) -> Double { file.thresholds[w] ?? 0.5 }

    /// 얼굴 조각의 Apple Vision 특징 벡터. 학습(face_print)과 같게 1.4배 넓혀 정사각형으로 자른다.
    static func featurePrint(_ img: CIImage, face: CGRect, scale: Double = 1.4) -> [Double]? {
        let W = img.extent.width, H = img.extent.height
        let side = max(face.width * W, face.height * H) * scale
        let rect = CGRect(x: face.midX * W - side / 2, y: face.midY * H - side / 2, width: side, height: side).intersection(img.extent)
        guard rect.width > 8 else { return nil }
        let req = VNGenerateImageFeaturePrintRequest()
        req.imageCropAndScaleOption = .scaleFill
        try? VNImageRequestHandler(ciImage: img.cropped(to: rect), options: [:]).perform([req])
        guard let o = req.results?.first as? VNFeaturePrintObservation else { return nil }
        return o.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)).map(Double.init) }
    }
}
