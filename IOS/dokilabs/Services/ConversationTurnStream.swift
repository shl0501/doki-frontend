import Foundation

enum ConversationTurnEffect: Equatable, Sendable {
    case accepted(jobID: String, attempt: Int, executionMode: String)
    case appendDraft(delta: String, complete: String)
    case clearDraft
    /// `audioURL` 은 저작된 첫 마디(turn 0)에만 있다 — 그 소리는 회선이 아니라 이 파일로 낸다.
    case commit(segments: [String], audioURL: URL? = nil)
    case affinity(ConversationStreamEvent.AssessmentReady)
}

struct ConversationTurnState: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        case idle
        case open
        case succeeded
        case failed
    }

    var phase: Phase = .idle
    var jobID: String?
    var attempt: Int?
    var executionMode: String?
    var durableCursor: Int64?
    var draftID: String?
    var nextSeq: Int = 0
    var draftText: String = ""
    var draftUnusable: Bool = false
    var needsRecovery: Bool = false
    var retryableFailure: Bool = false
    var assessmentReceived: Bool = false

    mutating func prepareNextAttempt() {
        phase = .open
        draftID = nil
        nextSeq = 0
        draftText = ""
        draftUnusable = false
        needsRecovery = false
        retryableFailure = false
    }

    mutating func reduce(_ envelope: ConversationStreamEnvelope) -> [ConversationTurnEffect] {
        if phase == .failed { return [] }
        // 공략도 칩은 output_ready 뒤에 정상적으로 온다. 성공 종단 뒤에는 이 이벤트만 받는다.
        if phase == .succeeded {
            guard case .assessmentReady = envelope.event else { return [] }
        }
        switch envelope.event {
        case .accepted(let accepted):
            return reduceAccepted(accepted, id: envelope.id)
        case .draftDelta(let delta):
            return reduceDraft(delta)
        case .draftReset(let reset):
            return reduceReset(reset)
        case .sentence(let sentence):
            return reduceSentence(sentence, id: envelope.id)
        case .outputReady(let ready):
            return reduceOutputReady(ready, id: envelope.id)
        case .assessmentReady(let assessment):
            return reduceAssessment(assessment, id: envelope.id)
        case .failed(let failure):
            return reduceFailed(failure, id: envelope.id)
        case .ignored:
            return []
        }
    }

    mutating func markProtocolRecovery() -> [ConversationTurnEffect] {
        draftUnusable = true
        needsRecovery = true
        return clearDraftEffect()
    }

    private mutating func reduceAccepted(_ accepted: ConversationStreamEvent.Accepted, id: Int64?) -> [ConversationTurnEffect] {
        if accepted.generationJobId.isEmpty || accepted.attempt < 1 { return markProtocolRecovery() }
        if let jobID, jobID != accepted.generationJobId { return markProtocolRecovery() }
        if let attempt, accepted.attempt < attempt { return [] }
        if jobID == accepted.generationJobId, attempt == accepted.attempt {
            advanceCursor(id)
            return []
        }
        jobID = accepted.generationJobId
        attempt = accepted.attempt
        executionMode = accepted.executionMode
        phase = .open
        advanceCursor(id)
        return [.accepted(jobID: accepted.generationJobId, attempt: accepted.attempt, executionMode: accepted.executionMode)]
    }

    private mutating func reduceDraft(_ delta: ConversationStreamEvent.DraftDelta) -> [ConversationTurnEffect] {
        if draftUnusable { return [] }
        if let jobID, jobID != delta.generationJobId { return markProtocolRecovery() }
        if let attempt, attempt != delta.attempt { return markProtocolRecovery() }
        if let draftID, draftID != delta.draftId { return markProtocolRecovery() }
        if draftID == nil, delta.seq != 0 { return markProtocolRecovery() }
        if draftID != nil, delta.seq < nextSeq { return [] }
        if draftID != nil, delta.seq > nextSeq { return markProtocolRecovery() }
        draftID = delta.draftId
        nextSeq = delta.seq + 1
        draftText += delta.text
        return [.appendDraft(delta: delta.text, complete: draftText)]
    }

    private mutating func reduceReset(_ reset: ConversationStreamEvent.DraftReset) -> [ConversationTurnEffect] {
        if let attempt, attempt != reset.attempt { return markProtocolRecovery() }
        if let draftID, draftID != reset.discardedDraftId { return markProtocolRecovery() }
        return clearDraftEffect()
    }

    private mutating func reduceSentence(_ sentence: ConversationStreamEvent.Sentence, id: Int64?) -> [ConversationTurnEffect] {
        if let jobID, jobID != sentence.generationJobId { return markProtocolRecovery() }
        advanceCursor(id)
        return []
    }

    private mutating func reduceOutputReady(_ ready: ConversationStreamEvent.OutputReady, id: Int64?) -> [ConversationTurnEffect] {
        if let jobID, jobID != ready.generationJobId { return markProtocolRecovery() }
        if let attempt, attempt != ready.attempt { return markProtocolRecovery() }
        if let id, let durableCursor, id < durableCursor { return [] }
        phase = .succeeded
        advanceCursor(id)
        // 성공한 초안은 화면에서 지우지 않는다. UI 페이서가 남은 글자를 끝까지
        // 드러낸 뒤 정본과 맞춰야 문장들이 마지막 문장으로 순간 이동하지 않는다.
        draftID = nil
        nextSeq = 0
        draftText = ""
        return [.commit(segments: ready.segments.map(\.text).filter { !$0.isEmpty }, audioURL: ready.audioURL)]
    }

    private mutating func reduceFailed(_ failure: ConversationStreamEvent.StreamFailure, id: Int64?) -> [ConversationTurnEffect] {
        if let id, let durableCursor, id < durableCursor { return [] }
        phase = .failed
        retryableFailure = failure.retryable
        advanceCursor(id)
        return clearDraftEffect()
    }

    private mutating func reduceAssessment(
        _ assessment: ConversationStreamEvent.AssessmentReady,
        id: Int64?
    ) -> [ConversationTurnEffect] {
        if let jobID, jobID != assessment.generationJobId { return markProtocolRecovery() }
        if let attempt, attempt != assessment.attempt { return markProtocolRecovery() }
        if let id, let durableCursor, id <= durableCursor { return [] }
        if assessmentReceived { return [] }
        assessmentReceived = true
        advanceCursor(id)
        return [.affinity(assessment)]
    }

    private mutating func advanceCursor(_ id: Int64?) {
        guard let id else { return }
        if let durableCursor, id <= durableCursor { return }
        durableCursor = id
    }

    private mutating func clearDraftEffect() -> [ConversationTurnEffect] {
        let hadDraft = draftID != nil || !draftText.isEmpty
        draftID = nil
        nextSeq = 0
        draftText = ""
        return hadDraft ? [.clearDraft] : []
    }
}

struct ConversationTurnStream: Sendable {
    var transport: ConversationStreamTransport
    var sleep: @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    var jitter: @Sendable () -> Double = { Double.random(in: 0...0.25) }
    var maxPosts: Int = 4
    /// 미션 통화만 output_ready 뒤의 assessment_ready까지 읽는다.
    var awaitAssessment: Bool = false

    /// 성공한 턴의 서버 id. 추천 답변처럼 확정 턴에 매달린 후속 기능이 이 값을 쓴다.
    @discardableResult
    func run(request: ConversationTurnRequest, onEffect: @MainActor @escaping (ConversationTurnEffect) -> Void) async throws -> String? {
        var state = ConversationTurnState()
        var turnID: String?
        var posts = 0
        while posts < maxPosts {
            try Task.checkCancellation()
            posts += 1
            do {
                let connection = try await transport.post(request)
                if let id = connection.turnID { turnID = id }
                try await consume(connection.events, state: &state, onEffect: onEffect)
                if turnComplete(state) { return turnID }
                if state.phase == .failed, !state.retryableFailure { throw ConversationStreamAPI.StreamError.server(status: 200, code: "FAILED") }
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as ConversationStreamAPI.StreamError where error.isUnavailableHere || error.isInsufficientCredit {
                throw error
            } catch {
                // 답변 정본은 이미 확정됐고 호감도 칩만 늦은 경우, 화면의 자막을 지우지 않는다.
                // output_ready 전의 생성 스트림이 깨졌을 때만 미완성 초안을 걷는다.
                if state.phase != .succeeded {
                    await MainActor.run { onEffect(.clearDraft) }
                    state.draftText = ""
                    state.draftID = nil
                }
                if let turnID {
                    do {
                        if let recovered = try await recoverGET(characterRef: request.characterRef, turnID: turnID, after: state.durableCursor, state: &state, onEffect: onEffect) {
                            if recovered { return turnID }
                        }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch let recoveryError as ConversationStreamAPI.StreamError where recoveryError.shouldRetryStream {
                        // 복구 조회가 일시적으로 포화돼도 아래의 제한된 재시도는
                        // 기존 요청과 clientMessageID를 그대로 사용한다.
                    } catch let recoveryError as URLError where recoveryError.code != .cancelled {
                        // 전송 장애 역시 새 요청 신원을 만들지 않는다.
                    }
                }
            }
            if turnComplete(state) { return turnID }
            if posts >= maxPosts { break }
            let delay = min(retryDelay(for: posts) + jitter(), 10)
            try await sleep(delay)
            state.prepareNextAttempt()
        }
        throw ConversationStreamAPI.StreamError.server(status: 503, code: "STREAM_RETRY_EXHAUSTED")
    }

    private func consume(_ events: AsyncThrowingStream<ConversationStreamEnvelope, Error>, state: inout ConversationTurnState, onEffect: @MainActor (ConversationTurnEffect) -> Void) async throws {
        for try await envelope in events {
            try Task.checkCancellation()
            let effects = state.reduce(envelope)
            if !effects.isEmpty {
                await MainActor.run { effects.forEach(onEffect) }
            }
            if state.phase == .failed { return }
            if state.phase == .succeeded, !awaitAssessment || state.assessmentReceived { return }
            if state.needsRecovery { throw ConversationStreamAPI.StreamError.protocolViolation("stream") }
        }
        if (state.phase != .succeeded && state.phase != .failed)
            || (state.phase == .succeeded && awaitAssessment && !state.assessmentReceived) {
            throw ConversationStreamAPI.StreamError.server(status: 200, code: "UNEXPECTED_EOF")
        }
    }

    private func recoverGET(characterRef: String, turnID: String, after: Int64?, state: inout ConversationTurnState, onEffect: @MainActor (ConversationTurnEffect) -> Void) async throws -> Bool? {
        try await sleep(2)
        let connection = try await transport.events(characterRef: characterRef, turnID: turnID, afterEventID: after)
        try await consume(connection.events, state: &state, onEffect: onEffect)
        if state.phase == .failed, !state.retryableFailure {
            throw ConversationStreamAPI.StreamError.server(status: 200, code: "FAILED")
        }
        return turnComplete(state)
    }

    /// output_ready 뒤 칩까지 기다리기로 한 화면은 assessment_ready가 와야 턴이 끝난다.
    private func turnComplete(_ state: ConversationTurnState) -> Bool {
        state.phase == .succeeded && (!awaitAssessment || state.assessmentReceived)
    }

    private func retryDelay(for postCount: Int) -> TimeInterval {
        switch postCount {
        case 1: return 0.5
        case 2: return 1.0
        default: return 2.0
        }
    }
}
