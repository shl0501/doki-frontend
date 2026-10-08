import Foundation

enum AffinityLabels {
    static func isHidden(usedTurns: Int, assessedTurn: Int = 0) -> Bool {
        max(usedTurns, assessedTurn) >= 7
    }

    static func delta(_ delta: Int, category: String?, locale: String = LocaleStore.preferred) -> String {
        let names = ["INTEREST": "관심", "CARE": "배려", "CHARM": "매력", "SINCERITY": "진심", "CERTAINTY": "확신"]
        if delta == 0 { return LocaleStore.text("변화 없음", locale: locale) }
        let prefix = category.flatMap { names[$0] }.map { "\(LocaleStore.text($0, locale: locale)) " } ?? ""
        return "\(prefix)\(delta > 0 ? "+" : "")\(delta)"
    }
}
