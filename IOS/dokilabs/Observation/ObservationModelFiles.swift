import Foundation

/// 관찰 엔진이 읽는 모델 파일의 **이름표 한 곳**.
///
/// 분류기는 시험용 공개 자료로 학습한 것이다(제품 재학습 진행 중). 재학습이 끝나
/// `hand_model.product-20261009.json` 같은 파일이 나오면 그 파일을 `Observation/Models/`
/// 에 넣고 아래 이름 한 줄만 바꾼다. 다른 코드는 손대지 않는다.
///
/// SigLIP2 가 없으면(번들에서 빼면) 엔진은 `faceFinal` 만으로 표정을 보고, 혀·상황은 꺼진다.
nonisolated struct ObservationModelFiles: Sendable {
    // MARK: 파일 이름 — 바꿀 곳은 여기뿐이다
    static let faceSigLIPName = "face_model_siglip"
    static let faceFinalName = "face_model_final"
    static let handName = "hand_model"
    static let handPairName = "hand_pair_model"
    static let tongueName = "tongue_model"
    static let sceneName = "scene_words"
    /// 미리 컴파일한 Core ML 모델(ViT-B-16-SigLIP2 이미지 인코더 8비트, 약 88MB).
    static let siglipName = "SigLIP2"

    var faceSigLIP: URL?
    var faceFinal: URL?
    var hand: URL?
    var handPair: URL?
    var tongue: URL?
    var scene: URL?
    var siglip: URL?

    /// 번들에서 찾는다. 없는 파일은 nil 로 두고 엔진이 할 수 있는 만큼만 한다.
    static func bundled(_ bundle: Bundle = .main) -> ObservationModelFiles {
        func json(_ name: String) -> URL? { bundle.url(forResource: name, withExtension: "json") }
        return ObservationModelFiles(
            faceSigLIP: json(faceSigLIPName),
            faceFinal: json(faceFinalName),
            hand: json(handName),
            handPair: json(handPairName),
            tongue: json(tongueName),
            scene: json(sceneName),
            siglip: bundle.url(forResource: siglipName, withExtension: "mlmodelc")
        )
    }
}
