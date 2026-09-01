enum CallEntryPolicy {
    enum Route: Equatable {
        case stagePicker
        case girlfriend
    }

    /// nil 은 관계 캐시와 서버 응답이 모두 아직 없어서 프로필 조회가 필요하다는 뜻이다.
    static func route(cachedStage: Int?, serverStage: Int?) -> Route? {
        let effectiveStage: Int
        switch (cachedStage, serverStage) {
        case (nil, nil):
            return nil
        case let (cached?, server?):
            effectiveStage = max(cached, server)
        case let (cached?, nil):
            effectiveStage = cached
        case let (nil, server?):
            effectiveStage = server
        }

        return effectiveStage == RelationshipStage.girlfriend
            ? .girlfriend
            : .stagePicker
    }
}
