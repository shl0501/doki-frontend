import Foundation

enum CallStageCatalogError: Error, Equatable {
    case emptyStages
    case duplicateIndex(Int)
}

struct CallStageCatalog: Equatable {
    let stages: [CallStage]

    init(validating detail: CharacterProfileDetail) throws {
        guard !detail.stages.isEmpty else {
            throw CallStageCatalogError.emptyStages
        }

        var seen = Set<Int>()
        for option in detail.stages {
            guard seen.insert(option.index).inserted else {
                throw CallStageCatalogError.duplicateIndex(option.index)
            }
        }

        var previousRelationshipName: String?
        stages = detail.stages
            .sorted { $0.index < $1.index }
            .map { option in
                let stage = CallStage(
                    index: option.index,
                    name: option.label,
                    isUnlocked: option.unlocked,
                    isCleared: !option.isBonus && option.index <= detail.stage,
                    previousName: previousRelationshipName
                )
                if !option.isBonus {
                    previousRelationshipName = option.label
                }
                return stage
            }
    }

    var firstPlayable: CallStage? {
        stages.first(where: \.isPlayable)
    }

    func nextPlayable(after index: Int) -> CallStage? {
        stages.first { $0.index > index && $0.isPlayable }
    }

    func stage(index: Int) -> CallStage? {
        stages.first { $0.index == index }
    }
}
