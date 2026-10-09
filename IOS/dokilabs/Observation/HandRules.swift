// 앱 이식본: ondevice-observation-handoff/tools/vision-poc/HandRules.swift (2026-10-09). 타입에 nonisolated 만 붙였다(분석 큐에서 돈다).
// Apple Vision 손 관절 21개 → 손 모양. 그리고 손이 얼굴의 어디를 가리는지.
// 규칙은 golden_apple.py 의 shape() 와 같다. 한쪽을 고치면 다른 쪽도 고친다.
import CoreGraphics
import Foundation
import Vision

nonisolated struct Hand {
    /// 사진 기준 0~1, **아래가 0** (Vision 좌표). 믿음이 낮은 관절은 nil
    var joints: [CGPoint?]
    var shape: String?          // "thumbs_up" · "v_sign" · "hand_raised" · "fist" · "point" · nil
    var probs: [String: Double] = [:]   // 분류기의 모양별 확률 (분류기가 있을 때)
    var area: Double = 0
    var side: String = ""               // "왼손" · "오른손" · "" (Vision 이 모를 때). 사람 기준
}

/// 손이 얼굴의 어디에 있나. 얼굴 점이 알려 주는 자리와 손 관절이 겹치는지로 정한다(학습 없음).
nonisolated struct HandPlace {
    var name: String        // "입" · "턱 아래" · "몸 앞" …
    var touching: Bool      // 얼굴에 닿았나 (관절이 얼굴 상자 안)
    var dx: Double          // 손 가운데 − 얼굴 가운데, 얼굴 너비 단위 (+ 는 화면 오른쪽)
    var dy: Double          // 같은 것, 얼굴 높이 단위 (+ 는 위)
    var inside: Int         // 얼굴 상자 안에 든 관절 수

    var text: String { touching ? "\(name)에 닿음" : "\(name)에 있음" }
}

nonisolated enum HandRules {
    static let order: [VNHumanHandPoseObservation.JointName] = [
        .wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip, .indexMCP, .indexPIP, .indexDIP, .indexTip,
        .middleMCP, .middlePIP, .middleDIP, .middleTip, .ringMCP, .ringPIP, .ringDIP, .ringTip,
        .littleMCP, .littlePIP, .littleDIP, .littleTip]
    static let minConfidence: Float = 0.3

    static func request() -> VNDetectHumanHandPoseRequest {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 2
        return r
    }

    nonisolated(unsafe) static var classifier: HandClassifier?
    /// 분류기가 답을 못 낸 손에 규칙(가운뎃손가락·오케이)을 대신 쓸지. HaGRID v2 로 재서 정한다(hand_train2.py)
    nonisolated(unsafe) static var ruleFallback = false     // 2026-10-02: 분류기가 답이 없을 때 규칙이 낸 가운뎃손가락은 4개 중 3개, 오케이는 48개 중 44개가 틀렸다
    /// 두 손 손짓 분류기 (hand_pair_model.json). 없으면 두 손 하트만 규칙으로 본다
    nonisolated(unsafe) static var pairClassifier: HandClassifier?
    /// 켜질 수 있는 손 모양 전부. 화면 쪽에서 "최근 5번 중 3번" 을 셀 때 쓴다
    static let allShapes = ["thumbs_up", "thumbs_down", "v_sign", "hand_raised", "fist", "point", "middle_finger", "heart", "ok",
                            "pinky", "call", "rock", "gun", "l_sign"]

    /// 두 손 손짓: "heart" · "holy" · "timeout" · "xsign" · "frame" 또는 nil
    static func pairShape(_ a: Hand, _ b: Hand, _ size: CGSize) -> (name: String, p: Double)? {
        if let c = pairClassifier, let x = HandClassifier.pairFeatures(a.joints, b.joints, size) {
            if let far = c.file.max_wrist, let wrist = x.last, wrist > far { return nil }      // 두 손이 멀리 떨어져 있다 (두 팔을 든 자세 등)
            let probs = c.predict(x)
            guard let top = probs.max(by: { $0.value < $1.value }), top.key != "none", top.value >= c.threshold else { return nil }
            return (top.key, top.value)
        }
        return twoHandHeart(a, b, size) ? ("heart", 0.7) : nil
    }

    /// 분류기가 모르는 모양을 규칙으로 잡는다. 분류기의 답을 덮어쓴다.
    ///   가운뎃손가락: 중지만 펴고 검지·약지·새끼는 접음 (분류기는 이걸 "검지" 나 "그 밖" 으로 본다)
    ///   오케이: 엄지·검지 끝이 맞닿고 나머지 셋은 폄
    ///   손가락 하트: 엄지·검지 끝이 맞닿고(교차) 나머지 셋은 접음, 검지 끝이 뿌리보다 손목에서 멀다(주먹과 가르는 조건)
    static func ruleShape(_ j: [CGPoint?], _ size: CGSize) -> String? {
        guard j[0] != nil, j[5] != nil, j[9] != nil else { return nil }
        let p = j.map { $0.map { CGPoint(x: $0.x * size.width, y: (1 - $0.y) * size.height) } }
        func d(_ a: Int, _ b: Int) -> CGFloat? {
            guard let x = p[a], let y = p[b] else { return nil }
            return hypot(x.x - y.x, x.y - y.y)
        }
        // 손가락이 얼마나 펴졌나: 끝–손목 ÷ 가운데 마디–손목. 접힌 손가락은 관절이 가려 안 잡히기도 한다 → 0(접힘)으로 친다
        func reach(_ tip: Int, _ pip: Int) -> CGFloat {
            guard let a = d(tip, 0), let b = d(pip, 0), b > 0 else { return 0 }
            return a / b
        }
        let s = max(d(0, 9) ?? 0, 1e-6)
        let index = reach(8, 6), middle = reach(12, 10), ring = reach(16, 14), pinky = reach(20, 18)
        // 가운뎃손가락: 합성 사진 13장에서 중지 1.33~1.46, 나머지 1.2 아래
        // 잘못 잡으면 캐릭터가 "왜 욕해?" 라고 하게 되므로 조건을 하나 더 건다:
        // 중지 끝이 다른 손가락 끝(보이는 것)보다 손목에서 확실히 멀어야 한다. 검지나 약지 끝 중 하나는 보여야 한다
        if middle >= 1.28, index < 1.2, ring < 1.2, pinky < 1.2, let m0 = d(12, 0), p[8] != nil || p[16] != nil {
            let others = [8, 16, 20].compactMap { d($0, 0) }
            if others.allSatisfy({ m0 > $0 * 1.2 }) { return "middle_finger" }
        }
        guard let pinchRaw = d(4, 8) else { return nil }
        let pinch = pinchRaw / s
        if pinch < 0.28, middle >= 1.2, ring >= 1.2, pinky >= 1.2 { return "ok" }
        // 손가락 하트: 엄지는 펴고, 검지는 반쯤 세워 엄지와 엇갈리고, 나머지는 접음.
        // 합성 사진 14장에서 엄지–검지 끝 0.42~0.66(손 크기 단위), 검지 끝이 뿌리보다 1.34~1.66배 멀다.
        // 엄지 척(검지 접힘 ≈ 1.0)·검지 세움(엄지 접힘, 검지 1.75 이상)과 이 값으로 갈린다
        if let t17 = d(4, 17), let m17 = d(5, 17), let i0 = d(8, 0), let k0 = d(5, 0), k0 > 0 {
            let thumbOut = t17 > m17 * 1.2
            let indexHalf = i0 / k0
            // 조건을 조였다(2026-10-02): 실제 사진에서 턱에 댄 손·쉿 하는 손을 하트로 읽었다(546장 중 5장).
            // 나머지 세 손가락이 확실히 말려 있어야 하고(1.0 미만), 엄지가 더 분명히 나와야 한다 → 실제+HaGRID 962장에서 7 → 2장
            let thumbClear = t17 > m17 * 1.4
            if thumbOut, thumbClear, indexHalf >= 1.3, indexHalf <= 1.7, pinch <= 0.68, middle < 1.0, ring < 1.0, pinky < 1.0 { return "heart" }
        }
        return nil
    }

    /// 두 손 하트: 두 손의 검지 끝끼리, 엄지 끝끼리 가깝다
    static func twoHandHeart(_ a: Hand, _ b: Hand, _ size: CGSize) -> Bool {
        guard let ai = a.joints[8], let bi = b.joints[8], let at = a.joints[4], let bt = b.joints[4],
              let aw = a.joints[0], let am = a.joints[9], let bw = b.joints[0], let bm = b.joints[9] else { return false }
        func d(_ p: CGPoint, _ q: CGPoint) -> CGFloat { hypot((p.x - q.x) * size.width, (p.y - q.y) * size.height) }
        let s = (d(aw, am) + d(bw, bm)) / 2
        // 검지 끝이 엄지 끝보다 위에 있어야 하트 모양이다 (Vision 좌표는 위가 +)
        return d(ai, bi) < s * 0.6 && d(at, bt) < s * 0.6 && ai.y > at.y && bi.y > bt.y && d(ai, at) > s * 0.5
    }

    static func hands(_ results: [VNHumanHandPoseObservation], imageSize: CGSize) -> [Hand] {
        results.compactMap { obs in
            guard let pts = try? obs.recognizedPoints(.all) else { return nil }
            let joints: [CGPoint?] = order.map { j in
                guard let p = pts[j], p.confidence >= minConfidence else { return nil }
                return p.location
            }
            let known = joints.compactMap { $0 }
            guard known.count >= 6 else { return nil }
            var h = Hand(joints: joints, shape: shape(joints, imageSize))
            // Vision 의 chirality 는 사진에 보이는 대로다. 전면 카메라가 거울처럼 뒤집히지 않았으면 사람 기준과 같다
            h.side = obs.chirality == .left ? "왼손" : obs.chirality == .right ? "오른손" : ""
            h.area = Double((known.map(\.x).max()! - known.map(\.x).min()!) * (known.map(\.y).max()! - known.map(\.y).min()!))
            if let c = classifier, let x = HandClassifier.features(joints, imageSize) {
                h.probs = c.predict(x)
                h.shape = c.shape(h.probs)
            }
            if let rule = ruleShape(joints, imageSize) {
                let known = classifier?.classes ?? []
                if rule == "heart" {
                    // 한 손 손가락 하트는 학습 자료가 없어 규칙뿐이다. 분류기가 다른 모양을 냈으면 건드리지 않는다
                    // 손가락 하트를 손가락 욕으로 읽는 것이 가장 나쁜 실수라, 분류기가 가운뎃손가락이라 해도 하트 규칙이 맞으면 하트로 본다
                    // (실제 가운뎃손가락 166개 중 이 때문에 놓치는 것은 1개)
                    if h.shape == nil || h.shape == "middle_finger" || (!known.contains("ok") && !["v_sign", "hand_raised"].contains(h.shape!)) { h.shape = rule }
                } else if !known.contains(rule) {
                    h.shape = rule          // 분류기가 모르는 모양(이전 분류기의 가운뎃손가락·오케이)은 규칙이 이긴다
                } else if h.shape == nil, ruleFallback {
                    h.shape = rule          // 분류기가 아는 모양인데 확신이 없을 때만 규칙으로 메운다
                }
            }
            return h
        }
    }

    /// 손가락이 펴졌나로 판정한다. 픽셀 좌표(위가 0)로 바꿔 계산한다.
    static func shape(_ j: [CGPoint?], _ size: CGSize) -> String? {
        let need = [0, 2, 4, 5, 6, 8, 9, 10, 12, 14, 16, 17, 18, 20]
        guard need.allSatisfy({ j[$0] != nil }) else { return nil }
        let p = j.map { $0.map { CGPoint(x: $0.x * size.width, y: (1 - $0.y) * size.height) } ?? .zero }
        func d(_ a: Int, _ b: Int) -> CGFloat { hypot(p[a].x - p[b].x, p[a].y - p[b].y) }
        let size = max(d(0, 9), 1e-6)
        func out(_ tip: Int, _ pip: Int) -> Bool { d(tip, 0) > d(pip, 0) * 1.2 }
        let index = out(8, 6), middle = out(12, 10), ring = out(16, 14), pinky = out(20, 18)
        // 엄지: 끝이 새끼 뿌리에서 검지 뿌리보다 1.2배 멀면 편 것. HaGRID 절반에서 정하고 나머지 절반에서 잼
        // (손바닥 51 → 74%, 헛짚음 29 → 26). 예전 조건은 네 손가락만 편 손을 손바닥으로 읽었다.
        let thumb = d(4, 17) > d(5, 17) * 1.2 && d(4, 5) > size * 0.35
        let thumbAlone = d(4, 5) > size * 0.5
        if !(index || middle || ring || pinky), thumbAlone, p[4].y < p[2].y, p[4].y < p[5].y { return "thumbs_up" }
        if index, middle, !ring, !pinky, !thumb, d(8, 12) > size * 0.35 { return "v_sign" }   // 엄지까지 펴면 숫자 3
        if index, middle, ring, pinky, thumb { return "hand_raised" }
        if !(index || middle || ring || pinky), !thumbAlone { return "fist" }
        if index, !middle, !ring, !pinky { return "point" }
        return nil
    }

    /// 손가락 다섯(엄지·검지·중지·약지·새끼)이 각각 펴졌나. 판정 기준은 shape() 와 같다.
    static func fingers(_ j: [CGPoint?], _ size: CGSize) -> [Bool]? {
        let need = [0, 2, 4, 5, 6, 8, 9, 10, 12, 14, 16, 17, 18, 20]
        guard need.allSatisfy({ j[$0] != nil }) else { return nil }
        let p = j.map { $0.map { CGPoint(x: $0.x * size.width, y: (1 - $0.y) * size.height) } ?? .zero }
        func d(_ a: Int, _ b: Int) -> CGFloat { hypot(p[a].x - p[b].x, p[a].y - p[b].y) }
        let s = max(d(0, 9), 1e-6)
        func out(_ tip: Int, _ pip: Int) -> Bool { d(tip, 0) > d(pip, 0) * 1.2 }
        let thumb = d(4, 17) > d(5, 17) * 1.2 && d(4, 5) > s * 0.35
        return [thumb, out(8, 6), out(12, 10), out(16, 14), out(20, 18)]
    }

    /// 손이 얼굴의 어디에 있나 (사실만). 좌표는 모두 Vision 좌표(0~1, 아래가 0).
    ///   face  얼굴 상자 · eyes 두 눈+눈썹 영역 · mouth 입 영역
    /// 1. 관절이 얼굴 상자(조금 넓힌 것) 안에 3개 이상 → 닿음. 어느 부위인지는 안에 든 관절들의 가운데로 정한다
    /// 2. 아니면 얼굴에서 얼마나 떨어졌나(얼굴 크기 단위)로 근처 자리를 정한다
    static func place(_ h: Hand, face: CGRect?, eyes: CGRect?, mouth: CGRect?) -> HandPlace {
        let pts = h.joints.compactMap { $0 }
        let cx = pts.map(\.x).reduce(0, +) / CGFloat(pts.count), cy = pts.map(\.y).reduce(0, +) / CGFloat(pts.count)
        guard let f = face else { return HandPlace(name: "얼굴 없이 손만", touching: false, dx: 0, dy: 0, inside: 0) }
        let dx = Double((cx - f.midX) / f.width), dy = Double((cy - f.midY) / f.height)
        let grown = f.insetBy(dx: -f.width * 0.08, dy: -f.height * 0.08)
        let inFace = pts.filter { grown.contains($0) }
        if inFace.count >= 3 {
            // 얼굴 안의 관절 가운데가 어느 부위에 가까운가
            let ix = inFace.map(\.x).reduce(0, +) / CGFloat(inFace.count), iy = inFace.map(\.y).reduce(0, +) / CGFloat(inFace.count)
            let q = CGPoint(x: ix, y: iy)
            let name: String
            if let e = eyes, e.contains(q) { name = "눈" }
            else if let m = mouth, m.insetBy(dx: -m.width * 0.2, dy: -m.height * 0.3).contains(q) { name = "코·입" }
            else if let e = eyes, iy > e.maxY { name = "이마" }
            else if let m = mouth, iy < m.minY { name = "턱" }
            else { name = "볼" }
            return HandPlace(name: name, touching: true, dx: dx, dy: dy, inside: inFace.count)
        }
        let name: String
        if dy > 0.75, abs(dx) < 1.2 { name = "머리 위" }
        else if abs(dx) >= 0.55, abs(dx) < 1.0, dy > -0.3, dy < 0.5 { name = "귀 옆" }
        else if abs(dx) < 0.7, dy <= -0.55, dy > -1.3 { name = "턱 아래" }
        else if abs(dx) < 1.8, dy > -0.8 { name = "얼굴 옆" }
        else { name = "몸 앞" }
        return HandPlace(name: name, touching: false, dx: dx, dy: dy, inside: inFace.count)
    }

    /// 손 관절이 이 영역(Vision 좌표) 안에 몇 개 있나
    static func covering(_ hands: [Hand], _ rect: CGRect) -> Int {
        hands.reduce(0) { n, h in n + h.joints.compactMap { $0 }.filter { rect.contains($0) }.count }
    }
}

/// 손 모양 분류기 (hand_model.json). 입력은 hand_train.py 의 hand_features() 와 같은 57개.
nonisolated struct HandClassifier {
    struct Layer: Decodable { let w: [[Double]]; let b: [Double] }
    struct File: Decodable {
        let classes: [String]; let mean: [Double]; let std: [Double]; let layers: [Layer]; let threshold: Double
        let thresholds: [String: Double]?       // 모양별 문턱 (가운뎃손가락은 더 확실할 때만)
        let ensemble: [[Layer]]?                // 씨앗만 다른 신경망들. 있으면 layers 와 함께 확률을 평균한다
        let max_wrist: Double?                  // 두 손 분류기: 두 손목 사이가 손 크기의 이 배수보다 멀면 손짓이 아니다
    }
    let file: File
    var classes: [String] { file.classes }
    var threshold: Double { file.threshold }
    func threshold(for name: String) -> Double { file.thresholds?[name] ?? file.threshold }

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        file = f
    }

    /// Vision 관절(아래가 0, 0~1) → 57개. 손목이 (0,0), 손목–중지 뿌리가 1, 엄지가 +x 쪽.
    static func features(_ j: [CGPoint?], _ size: CGSize) -> [Double]? {
        guard j[0] != nil, j[5] != nil, j[9] != nil, j[17] != nil else { return nil }
        let px = j.map { p -> (Double, Double) in
            let q = p ?? j[0]!
            return (Double(q.x * size.width), Double((1 - q.y) * size.height))
        }
        let (ox, oy) = px[0]
        let scale = max(hypot(px[9].0 - ox, px[9].1 - oy), 1e-6)
        var q = px.map { (($0.0 - ox) / scale, ($0.1 - oy) / scale) }
        if q[1].0 < q[17].0 { q = q.map { (-$0.0, $0.1) } }
        func d(_ a: Int, _ b: Int) -> Double { hypot(q[a].0 - q[b].0, q[a].1 - q[b].1) }
        let ext = [(4, 2), (8, 6), (12, 10), (16, 14), (20, 18)].map { d($0.0, 0) / max(d($0.1, 0), 1e-6) }
        let tips = [4, 8, 12, 16, 20]
        var pair: [Double] = []
        for i in 0..<tips.count { for k in (i + 1)..<tips.count { pair.append(d(tips[i], tips[k])) } }
        return q.flatMap { [$0.0, $0.1] } + ext + pair
    }

    func predict(_ x: [Double]) -> [String: Double] {
        let z = zip(x, zip(file.mean, file.std)).map { ($0 - $1.0) / $1.1 }
        func run(_ layers: [Layer]) -> [Double] {
            var v = z
            for (k, layer) in layers.enumerated() {
                var y = layer.b
                for (i, row) in layer.w.enumerated() { y[i] += zip(v, row).reduce(0) { $0 + $1.0 * $1.1 } }
                v = k < layers.count - 1 ? y.map { max(0, $0) } : y
            }
            let m = v.max() ?? 0
            let e = v.map { exp($0 - m) }
            let sum = e.reduce(0, +)
            return e.map { $0 / sum }
        }
        let all = [file.layers] + (file.ensemble ?? [])
        var p = [Double](repeating: 0, count: classes.count)
        for layers in all { for (i, q) in run(layers).enumerated() where i < p.count { p[i] += q / Double(all.count) } }
        return Dictionary(uniqueKeysWithValues: zip(classes, p))
    }

    /// 두 손 → 110개. hand_pair_train.py 의 pair_features() 와 같아야 한다.
    /// 두 손목의 가운데가 (0,0), 두 손 크기의 평균이 1, 화면에서 왼쪽 손이 먼저. 관절 84 + 손끝 사이 25 + 손목 사이 1
    static func pairFeatures(_ j1: [CGPoint?], _ j2: [CGPoint?], _ size: CGSize) -> [Double]? {
        guard j1[0] != nil, j1[9] != nil, j2[0] != nil, j2[9] != nil else { return nil }
        func px(_ j: [CGPoint?]) -> [(Double, Double)] {
            j.map { p in
                let q = p ?? j[0]!
                return (Double(q.x * size.width), Double((1 - q.y) * size.height))
            }
        }
        var a = px(j1), b = px(j2)
        if a[0].0 > b[0].0 { swap(&a, &b) }
        func dist(_ p: (Double, Double), _ q: (Double, Double)) -> Double { hypot(p.0 - q.0, p.1 - q.1) }
        let ox = (a[0].0 + b[0].0) / 2, oy = (a[0].1 + b[0].1) / 2
        let scale = max((dist(a[0], a[9]) + dist(b[0], b[9])) / 2, 1e-6)
        let qa = a.map { (($0.0 - ox) / scale, ($0.1 - oy) / scale) }, qb = b.map { (($0.0 - ox) / scale, ($0.1 - oy) / scale) }
        let tips = [4, 8, 12, 16, 20]
        var cross: [Double] = []
        for i in tips { for k in tips { cross.append(dist(qa[i], qb[k])) } }
        return (qa + qb).flatMap { [$0.0, $0.1] } + cross + [dist(qa[0], qb[0])]
    }

    /// 켜진 모양 (1등이면서 문턱 이상, "other" 는 켜지지 않는다)
    func shape(_ p: [String: Double]) -> String? {
        guard let top = p.max(by: { $0.value < $1.value }), top.key != "other", top.value >= (file.thresholds?[top.key] ?? threshold) else { return nil }
        return top.key
    }
}
