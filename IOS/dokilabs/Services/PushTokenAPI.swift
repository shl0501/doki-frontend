import Foundation

/// 계정 전환·로그아웃의 등록/해제를 순서대로 서버에 반영한다.
@MainActor
enum PushTokenAPI {
    private static var lastSent: String?
    private static var lastMember: Int?
    private static var pending: Task<Void, Never>?

    /// 서버에 알릴 기기 알람 목록. `.none` 이면 아직 맞춰 보지 않았다(알릴 것이 없다).
    /// `.some(nil)` 은 "이 기기는 기기 알람을 쓰지 않는다"(권한 거부)이다.
    private static var desiredAlarms: [MorningCallAlarms.Mirrored]?? = .none
    private struct AlarmReport: Equatable {
        var token: String
        var member: Int
        var alarms: [MorningCallAlarms.Mirrored]?
    }
    private static var lastAlarmReport: AlarmReport?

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
                // 주인이 바뀌면 서버가 이 기기의 알람 표시를 비운다. 등록 뒤에 다시 알린다.
                lastAlarmReport = nil
            }
        }
        pending = task
        await task.value
        await flushAlarmReport()
    }

    /// "이 기기는 이 모닝콜들을 기기 알람으로 울린다"를 서버에 알린다. 서버는 그 예약의 회차
    /// 푸시를 이 기기에만 소리 없이 보낸다. nil 이면 기기 알람을 쓰지 않는다(소리 푸시를 받는다).
    ///
    /// 토큰 등록과 같은 순서 줄에 세운다 — 등록(주인 변경)이 알림보다 늦게 도착하면 서버가 방금
    /// 알린 표시를 비운다. 토큰이 아직 없으면 등록이 끝날 때 다시 보낸다.
    static func reportAlarms(_ alarms: [MorningCallAlarms.Mirrored]?) async {
        desiredAlarms = .some(alarms)
        await flushAlarmReport()
    }

    private static func flushAlarmReport() async {
        guard case .some(let alarms) = desiredAlarms, !TokenStore.isGuest,
              let member = TokenStore.member?.id, let auth = TokenStore.accessToken,
              let token = PushService.shared.latestToken, !token.isEmpty else { return }
        let report = AlarmReport(token: token, member: member, alarms: alarms)
        if lastAlarmReport == report { return }
        let previous = pending
        let task = Task { @MainActor in
            await previous?.value
            guard TokenStore.member?.id == member, TokenStore.accessToken == auth, !TokenStore.isGuest else { return }
            if await sendAlarms(report, auth: auth) { lastAlarmReport = report }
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
        desiredAlarms = .none
        lastAlarmReport = nil
        guard let token, let auth else { return }
        let previous = pending
        pending = Task { @MainActor in
            await previous?.value
            _ = await send(token: token, auth: auth, method: "DELETE")
        }
    }

    private static func sendAlarms(_ report: AlarmReport, auth: String) async -> Bool {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: "/api/v1/me/morning-call-alarms"))
        request.httpMethod = "PUT"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(auth)", forHTTPHeaderField: "Authorization")
        let alarms: Any = report.alarms.map { list in
            list.map { ["character_id": $0.characterID, "revision": $0.revision] }
        } ?? NSNull()
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["token": report.token, "alarms": alarms])
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        // 404: 아직 이 회원의 기기로 등록되지 않았다. 토큰 등록이 끝나면 다시 보낸다.
        return (200..<300).contains(http.statusCode)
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
