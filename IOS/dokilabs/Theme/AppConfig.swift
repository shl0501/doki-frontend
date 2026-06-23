import Foundation

enum AppConfig {
    static var googleIOSClientID: String {
        string(for: "GIDClientID")
    }

    static var apiBaseURL: URL {
        guard let url = URL(string: string(for: "APIBaseURL")) else {
            preconditionFailure("APIBaseURL is invalid")
        }
        return url
    }

    private static func string(for key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            preconditionFailure("\(key) is missing from Info.plist")
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else {
            preconditionFailure("\(key) is not configured. Copy Config/Secrets.xcconfig.example to Secrets.xcconfig")
        }

        return trimmed
    }
}
