// SigLIP2 B/16 이미지 인코더 (Core ML, 8비트, 88MB, Apache-2.0). 얼굴 조각 → 768개 숫자.
// Apple 특징 벡터와 달리 "뜻" 을 담아서, 합성 사진으로만 가르친 분류기가 실제 사진에서도 듣는다
// (혀 내밀기: 합성으로 학습 → 실제 21장 중 18장, 헛짚음 0. Apple 특징 벡터는 0장).
// 앱 이식본: ondevice-observation-handoff/tools/vision-poc/SigLIP.swift (2026-10-09). Mac 전용 컴파일 경로는 뺐다.
import CoreImage
import CoreML
import Foundation
import Vision

nonisolated final class SigLIPEncoder {
    let model: MLModel
    let inputName: String
    let constraint: MLImageConstraint
    private let context = CIContext()
    static let faceScale = 1.6       // 얼굴 상자의 몇 배를 자르나. face_embed(학습 자료)와 같아야 한다

    /// 앱에서는 미리 컴파일한 `.mlmodelc` 를 번들에 넣는다. 파일 이름은 `ObservationModelFiles` 한 곳에서 정한다.
    init?(modelURL url: URL) {
        let cfg = MLModelConfiguration()
        cfg.computeUnits = .cpuAndNeuralEngine
        guard let m = try? MLModel(contentsOf: url, configuration: cfg),
              let (name, desc) = m.modelDescription.inputDescriptionsByName.first.map({ ($0.key, $0.value) }),
              let c = desc.imageConstraint else { return nil }
        model = m
        inputName = name
        constraint = c
    }

    /// 얼굴 상자(Vision 좌표 0~1) → 자를 자리(픽셀). 사진 밖은 잘라 낸다.
    static func faceRect(_ box: CGRect, in extent: CGRect) -> CGRect {
        let side = max(box.width * extent.width, box.height * extent.height) * faceScale
        return CGRect(x: extent.minX + box.midX * extent.width - side / 2, y: extent.minY + box.midY * extent.height - side / 2,
                      width: side, height: side).intersection(extent)
    }

    /// 조각을 정사각형으로 눌러(scaleFill) 넣고, 길이 1 로 맞춘 임베딩을 낸다
    func embed(_ img: CIImage, rect: CGRect) -> [Double]? {
        guard rect.width > 8, rect.height > 8, let cg = context.createCGImage(img, from: rect),
              let value = try? MLFeatureValue(cgImage: cg, constraint: constraint,
                                              options: [.cropAndScale: VNImageCropAndScaleOption.scaleFill.rawValue]),
              let out = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: [inputName: value])),
              let arr = out.featureNames.compactMap({ out.featureValue(for: $0)?.multiArrayValue }).first else { return nil }
        var e = (0..<arr.count).map { arr[$0].doubleValue }
        let norm = e.reduce(0) { $0 + $1 * $1 }.squareRoot()
        if norm > 0 { e = e.map { $0 / norm } }
        return e
    }
}
