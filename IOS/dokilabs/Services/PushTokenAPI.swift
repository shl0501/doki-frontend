import Foundation

/// 계정 전환·로그아웃의 등록/해제를 순서대로 서버에 반영한다.
@MainActor
enum PushTokenAPI {
    private static var lastSent: String?
    private static var lastMember: Int?
    private static var pending: Task<Void, Never>?

    static var isRegisteredForCurrentMember: Bool {
        lastSent != nil && lastMember == TokenStore.member?.id && !TokenStore.isGuest
    }

    static func register(_ token: String) async {
        guard !token.isEmpty, !TokenStore.isGuest,
              let member = TokenStore.member?.id, let auth = TokenStore.accessToken else { return }
        if lastSent == token && lastMember == member { return }
        let previous = pending
        let task = Task { @MainActor in
            await previous?.value
            guard TokenStore.member?.id == member, TokenStore.accessToken == auth, !TokenStore.isGuest else { return }
            if await send(token: token, auth: auth, method: "POST") {
                lastSent = token
                lastMember = member
            }
        }
        pending = task
        await task.value
    }

    static func resend() async {
        lastSent = nil
        guard let token = PushService.shared.currentToken else { return }
        await register(token)
    }

    /// TokenStore를 비우기 전에 호출한다. 재로그인 등록은 이 해제 요청 뒤에 실행된다.
    static func unregister() {
        let token = PushService.shared.currentToken
        let auth = TokenStore.accessToken
        lastSent = nil
        lastMember = nil
        guard let token, let auth else { return }
        let previous = pending
        pending = Task { @MainActor in
            await previous?.value
            _ = await send(token: token, auth: auth, method: "DELETE")
        }
    }

    private static func send(token: String, auth: String, method: String) async -> Bool {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: "/api/v1/me/push-token"))
        request.httpMethod = method
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(auth)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["token": token, "device_type": "ios"])
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }
}
