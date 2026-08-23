import Foundation

/// 앱 안에서 벌어진 일을 서버 로그에 남긴다.
///
/// 시뮬레이터의 print·NSLog 가 콘솔로 안 올라오는 경우가 있어, 어디까지 갔는지
/// 알 방법이 없었다. 다리에 한 줄 보내면 서버 로그에서 바로 보인다.
/// 진단용이라 실패해도 무시한다.
enum AppTrace {
    static func send(_ step: String) {
        Task {
            var req = URLRequest(url: AppConfig.audioBridgeBaseURL.appending(path: "/trace"))
            req.httpMethod = "POST"
            req.timeoutInterval = 5
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: ["step": step])
            _ = try? await URLSession.shared.data(for: req)
        }
    }
}
