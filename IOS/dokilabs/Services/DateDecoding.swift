import Foundation

extension JSONDecoder.DateDecodingStrategy {
    /// 소수점 초가 있어도 없어도 읽는 ISO8601.
    ///
    /// `.iso8601` 은 소수점 초를 못 읽는다. 그런데 서버(FastAPI + PostgreSQL)는
    /// `2026-08-16T17:59:26.420599Z` 처럼 마이크로초까지 붙여 보낸다. 그대로 두면
    /// 날짜 필드 하나 때문에 **응답 전체 디코딩이 실패한다** — 목록이 통째로 비어 보이는데
    /// 서버는 200 을 준 상태라 원인을 찾기 어렵다.
    static let flexibleISO8601 = custom { decoder in
        let raw = try decoder.singleValueContainer().decode(String.self)
        let candidates: [ISO8601DateFormatter.Options] = [
            [.withInternetDateTime, .withFractionalSeconds],
            [.withInternetDateTime],
        ]
        for options in candidates {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = options
            if let date = formatter.date(from: raw) { return date }
        }
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "날짜 형식을 읽을 수 없습니다: \(raw)")
        )
    }
}
