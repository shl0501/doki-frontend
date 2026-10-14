import Foundation

/// 앱 언어 선택값. 번역 리소스는 String Catalog가 읽고, 이 값은 다음 실행에도 유지된다.
enum LocaleStore {
    private static var selectionVersion = 0
    static let key = "dokilabs.preferredLocale"
    static let supported = ["ko-KR", "en-US", "ja-JP", "hi-IN", "es-ES"]

    static func contentLocale(for locale: String) -> String? {
        switch locale {
        case "ko-KR": return "ko"
        case "en-US": return "en"
        case "ja-JP": return "ja"
        case "hi-IN": return "hi"
        case "es-ES": return "es"
        default: return nil
        }
    }

    static var preferred: String {
        get {
            if let saved = UserDefaults.standard.string(forKey: key), supported.contains(saved) { return saved }
            switch Locale.current.language.languageCode?.identifier {
            case "ko": return "ko-KR"
            case "ja": return "ja-JP"
            case "hi": return "hi-IN"
            case "es": return "es-ES"
            default: return "en-US"
            }
        }
        set {
            guard supported.contains(newValue) else { return }
            selectionVersion &+= 1
            UserDefaults.standard.set(newValue, forKey: key)
        }
    }

    /// Interpolated labels also use the app's selected language, rather than the OS language.
    static func text(_ key: String, locale: String = preferred) -> String {
        let language = locale.split(separator: "-").first.map(String.init) ?? "en"
        guard let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: "Localizable")
    }

    private enum SyncResult { case restored, superseded, failed }
    private static var serverSync: (generation: Int, sequence: Int, task: Task<SyncResult, Never>)?
    private static var syncSequence = 0

    @discardableResult
    static func syncWithServer(transport: URLSession = .shared) async -> Bool {
        await synchronizeAccountLocale(transport: transport) == .restored
    }

    /// 최초 GET부터 콘텐츠 보정까지 공유하여 새 통화도 전체 복원을 기다린다.
    private static func synchronizeAccountLocale(transport: URLSession) async -> SyncResult {
        await GuestSession.ensure()
        let generation = TokenStore.sessionGeneration
        if let sync = serverSync, sync.generation == generation { return await sync.task.value }
        syncSequence &+= 1
        let sequence = syncSequence
        let task = Task {
            // 대기자가 재시도하기 전에 정리하며, 이전 작업은 새 작업의 포인터를 지우지 않는다.
            defer { if serverSync?.sequence == sequence { serverSync = nil } }
            return await restoreAccountLocale(transport: transport, ownerGeneration: generation)
        }
        serverSync = (generation, sequence, task)
        return await task.value
    }

    /// 복원을 시작한 뒤 선택이나 계정이 바뀌면 오래된 응답을 적용하지 않는다.
    private static func restoreAccountLocale(transport: URLSession, ownerGeneration: Int) async -> SyncResult {
        guard ownerGeneration == TokenStore.sessionGeneration else { return .superseded }
        guard (try? await MemberAPI.retryDirtyPreferences(transport: transport)) != nil else { return .failed }
        await GuestSession.ensure()
        guard ownerGeneration == TokenStore.sessionGeneration else { return .superseded }
        guard let token = TokenStore.accessToken else { return .failed }
        let guest = TokenStore.isGuest
        let selection = selectionVersion
        let intent = MemberAPI.preferenceIntentVersion
        let currentLocale = preferred
        guard let me = try? await MemberAPI.me(transport: transport) else { return .failed }
        guard !Task.isCancelled, selection == selectionVersion, intent == MemberAPI.preferenceIntentVersion,
              token == TokenStore.accessToken, ownerGeneration == TokenStore.sessionGeneration,
              guest == TokenStore.isGuest else { return .superseded }
        let serverLocale = me.preferredLocale.flatMap { supported.contains($0) ? $0 : nil }
        let locale = MemberAPI.selectedPreferenceLocale ?? (guest ? currentLocale : serverLocale ?? currentLocale)
        guard let content = contentLocale(for: locale) else { return .failed }
        var bodies: [[String: String]] = []
        if me.contentLocale != content { bodies.append(["content_locale": content]) }
        if !guest && serverLocale != locale { bodies.append(["preferred_locale": locale]) }
        if !bodies.isEmpty {
            let save = MemberAPI.enqueuePreferenceWrite(bodies, transport: transport) {
                selection == selectionVersion && !Task.isCancelled
            }
            let savingIntent = MemberAPI.preferenceIntentVersion
            guard (try? await save.value) != nil else { return .failed }
            guard savingIntent == MemberAPI.preferenceIntentVersion else { return .superseded }
        }
        guard selection == selectionVersion, token == TokenStore.accessToken,
              guest == TokenStore.isGuest, ownerGeneration == TokenStore.sessionGeneration,
              !Task.isCancelled else { return .superseded }
        if !guest { preferred = locale }
        return .restored
    }

    /// 새 통화만 현재 언어를 확인한다. 기존 run/turn 복구 경로에는 적용하지 않는다.
    static func prepareForNewCall(transport: URLSession = .shared) async throws {
        await GuestSession.ensure()
        let owner = TokenStore.sessionGeneration
        try await MemberAPI.retryDirtyPreferences(transport: transport)
        while true {
            guard owner == TokenStore.sessionGeneration else { throw URLError(.cancelled) }
            let restored = await synchronizeAccountLocale(transport: transport)
            guard owner == TokenStore.sessionGeneration else { throw URLError(.cancelled) }
            if restored == .superseded { continue }
            guard restored == .restored else { throw URLError(.badServerResponse) }
            let selection = selectionVersion
            guard let content = contentLocale(for: preferred) else { throw URLError(.badURL) }
            try await MemberAPI.updateContentLocale(content, transport: transport)
            try await MemberAPI.waitForPreferenceWrites()
            guard owner == TokenStore.sessionGeneration else { throw URLError(.cancelled) }
            if selection == selectionVersion { return }
        }
    }
}
