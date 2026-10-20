import Foundation

/// MY 탭 출석 보상(2026-10-21 계약 "추가 2"). 하루 1회 출석하면 무상 크레딧을 준다.
///
/// 보상표·연속 일수·하루 경계(KST 0시)는 전부 서버가 정한다. 앱은 받아서 그리고, 버튼을 누르면 POST 한다.
struct AttendanceStatus: Decodable, Equatable {
    let enabled: Bool
    /// 1일차부터 7일차까지의 보상.
    let rewards: [Int]
    let checkedToday: Bool
    /// 출석했으면 오늘 받은 일차, 아니면 오늘 출석하면 될 일차(1...7).
    let todayDay: Int
    let todayReward: Int
    /// 출석했으면 오늘 포함 연속 일수, 아니면 이어질 경우의 직전 연속 일수(끊겼으면 0).
    let streak: Int
    let creditBalance: Int?

    enum CodingKeys: String, CodingKey {
        case enabled, rewards, streak
        case checkedToday = "checked_today"
        case todayDay = "today_day"
        case todayReward = "today_reward"
        case creditBalance = "credit_balance"
    }

    init(enabled: Bool, rewards: [Int], checkedToday: Bool, todayDay: Int, todayReward: Int, streak: Int, creditBalance: Int?) {
        self.enabled = enabled
        self.rewards = rewards
        self.checkedToday = checkedToday
        self.todayDay = todayDay
        self.todayReward = todayReward
        self.streak = streak
        self.creditBalance = creditBalance
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? false
        rewards = (try? c.decodeIfPresent([Int].self, forKey: .rewards)) ?? []
        checkedToday = (try? c.decodeIfPresent(Bool.self, forKey: .checkedToday)) ?? false
        todayDay = (try? c.decodeIfPresent(Int.self, forKey: .todayDay)) ?? 1
        todayReward = (try? c.decodeIfPresent(Int.self, forKey: .todayReward)) ?? 0
        streak = (try? c.decodeIfPresent(Int.self, forKey: .streak)) ?? 0
        creditBalance = try? c.decodeIfPresent(Int.self, forKey: .creditBalance)
    }

    /// 카드를 그려도 되는가. 꺼졌거나 보상표가 비면 숨긴다.
    var isShowable: Bool { enabled && !rewards.isEmpty }

    /// 칸 하나의 상태. 받은 칸은 체크, 오늘 칸은 강조.
    enum Cell: Equatable { case claimed, today, upcoming }

    /// `day`(1부터) 칸의 상태.
    ///
    /// 오늘 출석했으면 1...todayDay 가 받은 칸이다. 아직이면 오늘 칸 앞(1..<todayDay)이 이번 주기에 받은 칸이고
    /// todayDay 가 강조된다 — 연속이 끊기면 서버가 todayDay 를 1 로 돌려주므로 앞에 받은 칸이 없다.
    func cell(day: Int) -> Cell {
        if checkedToday { return day <= todayDay ? .claimed : .upcoming }
        if day < todayDay { return .claimed }
        return day == todayDay ? .today : .upcoming
    }

    /// 출석 직후 화면을 서버를 다시 부르지 않고 맞춘다.
    func applying(_ claim: AttendanceClaim) -> AttendanceStatus {
        AttendanceStatus(
            enabled: enabled,
            rewards: rewards,
            checkedToday: true,
            todayDay: claim.day ?? todayDay,
            todayReward: claim.already ? todayReward : claim.granted,
            streak: claim.streak ?? streak,
            creditBalance: claim.creditBalance ?? creditBalance
        )
    }
}

struct AttendanceClaim: Decodable, Equatable {
    let granted: Int
    let day: Int?
    let streak: Int?
    let checkedToday: Bool
    /// 같은 날 두 번째 요청. granted 는 0 이다.
    let already: Bool
    let creditBalance: Int?

    enum CodingKeys: String, CodingKey {
        case granted, day, streak, already
        case checkedToday = "checked_today"
        case creditBalance = "credit_balance"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        granted = (try? c.decodeIfPresent(Int.self, forKey: .granted)) ?? 0
        day = try? c.decodeIfPresent(Int.self, forKey: .day)
        streak = try? c.decodeIfPresent(Int.self, forKey: .streak)
        checkedToday = (try? c.decodeIfPresent(Bool.self, forKey: .checkedToday)) ?? true
        already = (try? c.decodeIfPresent(Bool.self, forKey: .already)) ?? false
        creditBalance = try? c.decodeIfPresent(Int.self, forKey: .creditBalance)
    }
}

enum AttendanceAPIError: Error, Equatable {
    /// 403 ATTENDANCE_DISABLED · GUEST_NOT_ALLOWED 등 서버가 준 code.
    case rejected(code: String?)
    case failed
}

enum AttendanceAPI {
    private static let path = "/api/v1/members/me/attendance"

    /// GET — 실패하면 throw. 부르는 쪽은 카드를 숨긴다.
    static func status(transport: URLSession = .shared) async throws -> AttendanceStatus {
        let data = try await send(method: "GET", transport: transport)
        return try JSONDecoder().decode(AttendanceStatus.self, from: data)
    }

    /// POST — 오늘 출석. 같은 날 두 번째는 서버가 already=true, granted=0 으로 준다.
    static func claim(transport: URLSession = .shared) async throws -> AttendanceClaim {
        let data = try await send(method: "POST", transport: transport)
        return try JSONDecoder().decode(AttendanceClaim.self, from: data)
    }

    private static func send(method: String, transport: URLSession) async throws -> Data {
        func once() async throws -> (Data, Int, String?) {
            var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
            request.httpMethod = method
            request.timeoutInterval = 15
            let token = TokenStore.accessToken
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            if method == "POST" {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = Data("{}".utf8)
            }
            let (data, response) = try await transport.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? -1, token)
        }
        var (data, status, token) = try await once()
        if status == 401 {
            await GuestSession.refresh(ifCurrentTokenIs: token)
            (data, status, token) = try await once()
        }
        guard (200..<300).contains(status) else {
            if status == 403 { throw AttendanceAPIError.rejected(code: errorCode(from: data)) }
            throw AttendanceAPIError.failed
        }
        return data
    }

    static func errorCode(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let detail = root["detail"] as? [String: Any] { return detail["code"] as? String }
        return root["detail"] as? String
    }
}
