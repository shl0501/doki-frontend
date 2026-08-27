import Foundation

/// 통화 한 판을 서버에 기록한다. 통화가 곧 미션이라, 이 기록이 관계 진행 이력이다(ADR-0015).
///
/// 시작할 때 서버가 "이번 판이 몇 단계에 도전하는지"를 박아 두고, 끝낼 때 성패를 받아
/// 성공이면 그 단계까지 관계를 올린다. 올리는 건 서버가 하고, 앱은 결과를 받아 쓰기만 한다.
enum CallSessionAPI {
    struct Session: Decodable {
        let callID: Int
        let missionStage: Int?

        enum CodingKeys: String, CodingKey {
            case callID = "call_id"
            case missionStage = "mission_stage"
        }
    }

    struct Outcome: Decodable {
        let missionStage: Int?
        let missionCleared: Bool?
        /// 종료 후 이 캐릭터와의 현재 단계(0..3).
        let stage: Int?
        /// 판정을 보여 줄 결말 영상. 도전한 단계의 성공본·실패본 중 결과에 맞는 쪽이다.
        /// 아직 안 올린 단계면 nil 이고, 그러면 앱은 번들의 기본 영상으로 떨어진다.
        let resultVideoURL: String?
        /// 정산이 만든 캐릭터의 마지막 대사(수락·거절). 결말 화면에 띄운다.
        let finalDialogue: String?
        /// 왜 그렇게 판정됐는지. 실패 안내에 쓸 수 있다.
        let reasonCodes: [String]

        enum CodingKeys: String, CodingKey {
            case missionStage = "mission_stage"
            case missionCleared = "mission_cleared"
            case stage
            case resultVideoURL = "result_video_url"
            case finalDialogue = "final_dialogue"
            case reasonCodes = "reason_codes"
        }
    }

    static func start(characterID: Int) async throws -> Session {
        try await post(path: "/api/v1/conversations/\(characterID)/calls", body: [:], as: Session.self)
    }

    /// 통화를 끝내고 미션 성패를 알린다.
    ///
    /// 성패 판정을 아직 서버가 하지 않아 앱이 알려 준다. 서버 판정 규칙이 정해지면
    /// 이 인자는 무시되고 서버가 정한다.
    static func end(callID: Int, missionCleared: Bool) async throws -> Outcome {
        try await post(
            path: "/api/v1/calls/\(callID)/end",
            body: ["mission_cleared": missionCleared],
            as: Outcome.self
        )
    }

    private static func post<T: Decodable>(
        path: String, body: [String: Any], as type: T.Type
    ) async throws -> T {
        await GuestSession.ensure()

        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard
            let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode)
        else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
