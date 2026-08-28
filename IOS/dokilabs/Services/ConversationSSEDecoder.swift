import Foundation

enum ConversationSSEDecoderError: Error, Equatable {
    case frameTooLarge
    case invalidUTF8
    case invalidEventID
}

nonisolated struct SSEFrame: Equatable, Sendable {
    let event: String?
    let id: Int64?
    let data: Data?
}

nonisolated struct ConversationSSEDecoder: Sendable {
    static let maximumFrameBytes = 262_144

    private var buffer = Data()
    private var finished = false

    mutating func feed(_ chunk: Data) throws -> [SSEFrame] {
        guard !finished else { return [] }
        buffer.append(chunk)
        var frames: [SSEFrame] = []
        while let found = delimiter(in: buffer) {
            let frameData = buffer.subdata(in: 0..<found.lowerBound)
            if frameData.count > Self.maximumFrameBytes {
                throw ConversationSSEDecoderError.frameTooLarge
            }
            buffer.removeSubrange(0..<found.upperBound)
            if let frame = try parseFrame(frameData) {
                frames.append(frame)
            }
        }
        if buffer.count > Self.maximumFrameBytes {
            throw ConversationSSEDecoderError.frameTooLarge
        }
        return frames
    }

    mutating func finish() {
        finished = true
        buffer.removeAll(keepingCapacity: false)
    }

    private func delimiter(in data: Data) -> Range<Int>? {
        let crlf = Data([0x0D, 0x0A, 0x0D, 0x0A])
        let lf = Data([0x0A, 0x0A])
        let crlfRange = data.range(of: crlf)
        let lfRange = data.range(of: lf)
        switch (crlfRange, lfRange) {
        case let (crlf?, lf?):
            return crlf.lowerBound <= lf.lowerBound ? crlf : lf
        case let (crlf?, nil):
            return crlf
        case let (nil, lf?):
            return lf
        case (nil, nil):
            return nil
        }
    }

    private func lineFragments(_ raw: Data) throws -> [String] {
        var lines: [String] = []
        var start = raw.startIndex
        var i = raw.startIndex
        while i < raw.endIndex {
            if raw[i] == 0x0A {
                var fragment = Data(raw[start..<i])
                if fragment.last == 0x0D { fragment.removeLast() }
                guard let line = String(data: fragment, encoding: .utf8) else {
                    throw ConversationSSEDecoderError.invalidUTF8
                }
                lines.append(line)
                start = raw.index(after: i)
            }
            i = raw.index(after: i)
        }
        if start < raw.endIndex {
            var fragment = Data(raw[start..<raw.endIndex])
            if fragment.last == 0x0D { fragment.removeLast() }
            guard let line = String(data: fragment, encoding: .utf8) else {
                throw ConversationSSEDecoderError.invalidUTF8
            }
            lines.append(line)
        }
        return lines
    }

    private func parseFrame(_ raw: Data) throws -> SSEFrame? {
        var event: String?
        var id: Int64?
        var dataLines: [String] = []
        for line in try lineFragments(raw) {
            if line.hasPrefix(":") { continue }
            if line.isEmpty { continue }
            let field: String
            let value: String
            if let colon = line.firstIndex(of: ":") {
                field = String(line[..<colon])
                var parsed = String(line[line.index(after: colon)...])
                if parsed.hasPrefix(" ") { parsed.removeFirst() }
                value = parsed
            } else {
                field = line
                value = ""
            }
            switch field {
            case "event":
                event = value
            case "id":
                id = try parseEventID(value)
            case "data":
                dataLines.append(value)
            default:
                break
            }
        }
        let payload: Data?
        if dataLines.isEmpty {
            payload = nil
        } else {
            payload = dataLines.joined(separator: "\n").data(using: .utf8)
        }
        if event == nil, id == nil, payload == nil {
            return nil
        }
        return SSEFrame(event: event, id: id, data: payload)
    }

    private func parseEventID(_ raw: String) throws -> Int64? {
        if raw.isEmpty { return nil }
        if raw.utf8.contains(0) { throw ConversationSSEDecoderError.invalidEventID }
        guard raw.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else {
            throw ConversationSSEDecoderError.invalidEventID
        }
        guard let value = Int64(raw) else {
            throw ConversationSSEDecoderError.invalidEventID
        }
        return value
    }
}
