import Foundation

/// 통화 받아쓰기 — 백엔드 `POST /api/v1/speech/transcribe`.
///
/// 녹음 한 편(WAV)을 올리면 글로 돌려받는다. 서버는 **살아 있는 본인 통화**를
/// 요구한다(`call_id`) — 전사 한 번이 곧 과금이라 통화에 묶어 게이트한다.
enum SpeechAPI {

    enum Failure: Error {
        /// 끝난 통화·남의 통화(403). 더 보내 봐야 소용없으니 호출부는 입력을 멈춘다.
        case callNotActive
        /// 서버가 전사를 못 하는 상태(503 등). 조용히 버리고 다음 마디를 기다린다.
        case unavailable
    }

    struct Response: Decodable { let text: String }

    /// 한 마디를 전사한다. 빈 문자열이 올 수 있다 — 아무 말도 안 담겼다는 뜻이지 오류가 아니다.
    static func transcribe(audioFile: URL, callID: Int) async throws -> String {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/speech/transcribe")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let boundary = "utterance-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func field(_ text: String) { body.append(Data(text.utf8)) }
        field("--\(boundary)\r\n")
        field("Content-Disposition: form-data; name=\"call_id\"\r\n\r\n\(callID)\r\n")
        field("--\(boundary)\r\n")
        field("Content-Disposition: form-data; name=\"audio\"; filename=\"speech.wav\"\r\n")
        field("Content-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: audioFile))
        field("\r\n--\(boundary)--\r\n")

        let (data, response) = try await URLSession.shared.upload(for: request, from: body)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        switch http.statusCode {
        case 200..<300:
            return try JSONDecoder().decode(Response.self, from: data).text
        case 403:
            throw Failure.callNotActive
        default:
            throw Failure.unavailable
        }
    }
}
