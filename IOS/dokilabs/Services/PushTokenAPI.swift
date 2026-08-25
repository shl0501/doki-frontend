import Foundation

/// FCM 토큰을 서버에 등록한다.
///
/// 토큰이 없으면 서버는 이 사람 폰이 어디 있는지 모른다 — 모닝콜을 보낼 주소가
/// 그것뿐이다. 토큰은 재설치·기기 변경·오래 미사용으로 바뀌므로 앱을 켤 때마다,
/// 그리고 Firebase 가 새 토큰을 줄 때마다 다시 보낸다. 같은 토큰을 몇 번 보내도
/// 서버에서 행이 늘지 않는다.
enum PushTokenAPI {
    /// 마지막으로 올린 토큰. 같은 값을 연달아 올리지 않기 위한 것뿐이라
    /// 앱이 죽으면 잊어도 된다 — 서버 쪽이 어차피 멱등이다.
    private static var lastSent: String?

    static func register(_ token: String) async {
        guard !token.isEmpty, token != lastSent else { return }
        // 로그인 전이면 보낼 주인이 없다. 로그인 직후 `resend()` 가 다시 부른다.
        guard let auth = TokenStore.accessToken else { return }

        var req = URLRequest(url: AppConfig.apiBaseURL.appending(path: "/api/v1/me/push-token"))
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(auth)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(
            withJSONObject: ["token": token, "device_type": "ios"]
        )

        guard let (_, res) = try? await URLSession.shared.data(for: req),
              let http = res as? HTTPURLResponse, (200..<300).contains(http.statusCode)
        else {
            print("[push] 토큰 등록 실패")
            return
        }
        lastSent = token
        print("[push] 토큰 등록 완료")
    }

    /// 로그인 직후처럼 "이제 주인이 생겼다" 싶을 때 마지막 토큰을 다시 올린다.
    static func resend() async {
        lastSent = nil
        guard let token = PushService.shared.currentToken else { return }
        await register(token)
    }
}
