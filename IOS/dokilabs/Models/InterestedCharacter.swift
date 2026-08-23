import Foundation

/// MY 탭의 '관심있는 캐릭터' 한 명.
/// 팔로우했거나 한 번이라도 대화한 캐릭터를 같은 모양으로 담는다.
struct InterestedCharacter: Identifiable, Equatable {
    let id: String
    let name: String
    /// 팔로우 목록과 대화 목록 중 사진이 있는 쪽으로 채워질 수 있어 var 다.
    var photoURL: URL?

    /// 팔로우한 캐릭터와 한 번이라도 대화한 캐릭터를 하나로 합쳐 온다.
    ///
    /// MY 탭과 모닝콜 화면이 같은 목록을 봐야 해서 여기로 뺐다. 각자 부르면 두 화면의
    /// '여자친구'가 어긋날 수 있다. 못 받아 오면 빈 배열이다 — 호출부는 그걸 '아무도 없음'과
    /// 구분해서 다뤄야 한다(구독 정리 같은 파괴적 동작의 근거로 쓰면 안 된다).
    static func loadAll() async -> [InterestedCharacter] {
        async let followed = FollowAPI.following()
        async let talked = ConversationAPI.list()

        var followRows: [FollowAPI.Row] = []
        var talkRows: [ConversationRow] = []
        do {
            followRows = try await followed
        } catch {
            AppTrace.record(error, context: "관심 목록(팔로우)")
        }
        do {
            talkRows = try await talked
        } catch {
            AppTrace.record(error, context: "관심 목록(대화)")
        }

        // 두 목록 모두 캐릭터마다 단계를 싣고 온다. 지나가는 김에 캐시를 채운다 —
        // MY 탭·채팅 목록의 여자친구 구분이 이 값을 본다.
        RelationshipStage.apply(
            Dictionary(
                followRows.map { (String($0.id), $0.stage) }
                    + talkRows.map { (String($0.characterId), $0.stage) },
                // 같은 캐릭터가 양쪽에 있으면 큰 값을 쓴다. 어느 쪽도 뒤처진 값을 줄 이유는
                // 없지만, 한쪽 응답이 오래된 경우 낮은 값으로 되돌아가지 않게 한다.
                uniquingKeysWith: max
            )
        )

        var merged: [Int: InterestedCharacter] = [:]
        for c in followRows {
            merged[c.id] = InterestedCharacter(
                id: String(c.id), name: c.name ?? "", photoURL: c.profilePhotoURL.flatMap(URL.init(string:))
            )
        }
        for row in talkRows {
            guard var existing = merged[row.characterId] else {
                merged[row.characterId] = InterestedCharacter(
                    id: String(row.characterId), name: row.characterName ?? "", photoURL: row.photoURL
                )
                continue
            }
            // 한쪽에만 사진이 있으면 그걸 쓴다. 먼저 넣은 쪽이 비어 있다고 해서
            // 아바타를 빈 자리로 두면 안 된다.
            if existing.photoURL == nil, let photo = row.photoURL {
                existing.photoURL = photo
                merged[row.characterId] = existing
            }
        }
        return merged.values.sorted { $0.id < $1.id }
    }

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
