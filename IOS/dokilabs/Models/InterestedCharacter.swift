import Foundation

/// MY 탭의 '관심있는 캐릭터' 한 명.
/// 팔로우했거나 한 번이라도 대화한 캐릭터를 같은 모양으로 담는다.
struct InterestedCharacter: Identifiable, Equatable {
    let id: String
    let name: String
    let photoURL: URL?

    var asCharacter: Character {
        Character(
            id: id,
            name: name,
            handle: "",
            desc: "",
            followers: "",
            posts: 0,
            online: true,
            hue: Double((Int(id) ?? 0) % 10) / 10
        )
    }
}
