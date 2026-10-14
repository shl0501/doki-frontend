import Foundation

struct ChatRequest: Encodable {
    let message: String
}

struct ChatVideo: Decodable, Equatable {
    let id: String
    let filename: String
    let url: String
    let description: String
}

struct ChatAudio: Decodable, Equatable {
    let url: String
    let format: String
    let durationSec: Double
    let data: String

    enum CodingKeys: String, CodingKey {
        case url, format, data
        case durationSec = "duration_sec"
    }
}

struct ChatResponse: Decodable, Equatable {
    let reply: String
    let video: ChatVideo
    let audio: ChatAudio
    let reason: String
}

struct VideoMetadata: Decodable, Identifiable, Equatable {
    let id: String
    let filename: String
    let description: String
    let emotions: [String]
    let triggers: [String]
}

enum ChatAPIError: LocalizedError {
    case invalidResponse
    case emptyMessage
    case server(message: String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return LocaleStore.text("서버 응답을 처리할 수 없습니다.")
        case .emptyMessage:
            return LocaleStore.text("메시지를 입력해 주세요.")
        case .server(let message):
            return message
        }
    }
}

enum ChatAPI {
    static func send(message: String) async throws -> ChatResponse {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ChatAPIError.emptyMessage
        }

        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: "api/chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(ChatRequest(message: trimmed))
        request.timeoutInterval = 60

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw ChatAPIError.server(message: networkMessage(for: error))
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ChatAPIError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw ChatAPIError.server(message: serverErrorMessage(from: data, statusCode: httpResponse.statusCode))
        }

        do {
            return try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            throw ChatAPIError.invalidResponse
        }
    }

    static func fetchVideos() async throws -> [VideoMetadata] {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: "api/videos"))
        request.httpMethod = "GET"
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw ChatAPIError.invalidResponse
        }

        return try JSONDecoder().decode([VideoMetadata].self, from: data)
    }

    static func resolveVideoURL(_ path: String) -> URL {
        resolveMediaURL(path)
    }

    static func resolveAudioURL(_ path: String) -> URL {
        resolveMediaURL(path)
    }

    static func audioURL(forFilename filename: String) -> URL {
        AppConfig.apiBaseURL.appending(path: "audio/\(filename)")
    }

    static func resolveMediaURL(_ path: String) -> URL {
        if let absolute = URL(string: path), absolute.scheme != nil {
            return absolute
        }

        if let relative = URL(string: path, relativeTo: AppConfig.apiBaseURL)?.absoluteURL {
            return relative
        }

        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return AppConfig.apiBaseURL.appending(path: trimmed)
    }

    static func videoURL(forFilename filename: String) -> URL {
        AppConfig.apiBaseURL.appending(path: "videos/\(filename)")
    }

    private static func serverErrorMessage(from data: Data, statusCode: Int) -> String {
        struct ErrorBody: Decodable {
            let detail: DetailValue?

            enum DetailValue: Decodable {
                case string(String)
                case items([ValidationItem])

                init(from decoder: Decoder) throws {
                    let container = try decoder.singleValueContainer()
                    if let value = try? container.decode(String.self) {
                        self = .string(value)
                        return
                    }
                    self = .items(try container.decode([ValidationItem].self))
                }
            }

            struct ValidationItem: Decodable {
                let msg: String
            }
        }

        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) {
            switch body.detail {
            case .string(let message) where !message.isEmpty:
                return message
            case .items(let items) where !items.isEmpty:
                return items.map(\.msg).joined(separator: "\n")
            default:
                break
            }
        }

        switch statusCode {
        case 422:
            return LocaleStore.text("메시지 형식이 올바르지 않습니다.")
        case 502:
            return LocaleStore.text("캐릭터 응답 또는 TTS 변환에 실패했습니다. 잠시 후 다시 시도해 주세요.")
        default:
            return LocaleStore.text("채팅 요청에 실패했습니다.")
        }
    }

    private static func networkMessage(for error: URLError) -> String {
        switch error.code {
        case .cannotFindHost, .dnsLookupFailed:
            return LocaleStore.text("서버 주소를 찾을 수 없습니다. API 주소를 확인해 주세요.")
        case .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet:
            return LocaleStore.text("서버에 연결할 수 없습니다. 백엔드가 실행 중인지 확인해 주세요.")
        case .timedOut:
            return LocaleStore.text("서버 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.")
        default:
            return LocaleStore.text("네트워크 오류로 요청에 실패했습니다.")
        }
    }
}
