import Foundation

/// 서버 예약이 원본이다. 성공 응답을 받은 뒤에만 화면의 신청 상태를 바꾼다.
enum MorningCallAPI {
    struct Schedule: Decodable {
        let character_id: Int
        let hour: Int
        let minute: Int
        let enabled: Bool
        let timezone: String
        let weekdays: [Int]
        /// 서버 예약 버전. 기기 알람을 이 버전 기준으로 맞췄다고 서버에 알린다.
        let revision: Int
        /// 이 예약이 이 기기로 울릴 수 있는가. 예약은 계정에 하나지만 받을 수 있는지는 기기 플랫폼마다
        /// 다르다(다른 기기에서 건 성인 캐릭터 예약은 iPhone 으로 울리지 않는다). false 면 알람을 걸지 않는다.
        /// 칸이 없는 옛 서버는 nil — 지금처럼 건다.
        let available_on_device: Bool?
    }
    struct ListResponse: Decodable { let schedules: [Schedule] }
    struct Occurrence: Decodable {
        let id: Int
        let character_id: Int
        let expires_at: Date
        let status: String
    }
    static func request(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Data {
        guard !TokenStore.isGuest, let token = TokenStore.accessToken else {
            throw CallSessionError.server(message: "로그인이 필요해요.")
        }
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: "/api/v1" + path))
        request.httpMethod = method
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode
            let message: String
            switch status {
            case 401: message = LocaleStore.text("다시 로그인해 주세요.")
            case 403: message = LocaleStore.text("여자친구 단계에서 모닝콜을 신청할 수 있어요.")
            case 409, 410: message = LocaleStore.text("이 모닝콜은 종료되었거나 받을 수 없어요.")
            case 404: message = LocaleStore.text("모닝콜을 이용할 수 없어요. 잠시 후 다시 시도해 주세요.")
            default: message = LocaleStore.text("모닝콜 요청을 처리하지 못했어요. 다시 시도해 주세요.")
            }
            throw CallSessionError.server(message: message)
        }
        return data
    }
    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        return try decoder.decode(type, from: data)
    }
    static func list() async throws -> [Schedule] {
        try decode(ListResponse.self, await request("/me/morning-calls")).schedules
    }
    static func save(_ characterID: String, schedule: MorningCallSchedule) async throws -> Schedule {
        guard let id = Int(characterID), id > 0 else { throw URLError(.badURL) }
        return try decode(Schedule.self, await request("/characters/\(id)/morning-call", method: "PUT", body: [
            "hour": schedule.hour, "minute": schedule.minute, "timezone": TimeZone.current.identifier,
            "weekdays": schedule.weekdays, "enabled": true,
        ]))
    }
    static func remove(_ characterID: String) async throws {
        guard let id = Int(characterID), id > 0 else { throw URLError(.badURL) }
        _ = try await request("/characters/\(id)/morning-call", method: "DELETE")
    }
    static func occurrence(_ id: Int) async throws -> Occurrence {
        try decode(Occurrence.self, await request("/morning-calls/\(id)"))
    }
    struct AcceptedCall: Decodable {
        let call_id: Int
        let status: String
    }
    static func accept(_ id: Int) async throws -> AcceptedCall {
        try decode(AcceptedCall.self, await request("/morning-calls/\(id)/accept", method: "POST"))
    }
    static func acknowledge(_ id: Int) async throws {
        _ = try await request("/morning-calls/\(id)/received", method: "POST")
    }
    static func decline(_ id: Int) async throws {
        _ = try await request("/morning-calls/\(id)/decline", method: "POST")
    }
}
