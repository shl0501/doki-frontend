import Foundation

/// 한 번의 분석에서 나온 관찰 항목 하나. **엔진 내부 열쇠 그대로**다.
///
/// `internalKey` 는 `ObservationTracker` 의 열쇠(`imp-smile`, `hand-오른손-v_sign-얼굴 옆` …)다.
/// 손 열쇠는 위치·모양이 이어 붙은 가변 문자열이라 서버에 그대로 약속할 어휘가 아니다 —
/// 밖으로 보낼 때는 `ObservationContract` 가 공개 열쇠로 바꾼다(손은 `detail.hand` 구조체에서).
nonisolated struct ObservationItem: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// 이어지는 상태(웃음, 손바닥 …). 지속시간이 있다.
        case state
        /// 순간 사건(끄덕임, 윙크, 돌아옴, 손 흔들기 …). 지속시간이 없고 한 번만 보낸다.
        case event
    }

    let internalKey: String
    /// 그 상태가 이어진 시간(초). 사건은 0.
    let duration: TimeInterval
    let observedAt: Date
    var kind: Kind = .state
    /// 약하게 본 것·횟수·손 모양/좌우/위치 같은 구조 정보.
    var detail = TrackerDetail()
}

/// 한 프레임 분석이 낸 관찰 묶음.
nonisolated struct ObservationSnapshot: Equatable, Sendable {
    let items: [ObservationItem]
    let observedAt: Date
}

/// 턴에 실을 후보 하나. `ago` 는 마지막으로 본 때부터 턴 시점까지(초).
nonisolated struct DrainedObservation: Equatable, Sendable {
    let item: ObservationItem
    let ago: TimeInterval
    /// 지난 턴에도 보냈고 그 뒤로 끊기지 않고 이어진 상태.
    let repeated: Bool
}

/// 지난 사용자 턴 이후 본 것을 모아 두었다가, 다음 턴을 보낼 때 꺼낸다(관찰 계약 v1 의 기기 쪽 고르기).
///
/// - 같은 열쇠가 끊기지 않고 이어지면 한 번의 일(occurrence)로 합친다(가장 최근 시각, 가장 긴 지속).
/// - `maxAge`(20초)보다 오래전에 마지막으로 본 것은 버린다.
/// - 사건은 **한 번만** 보낸다. 이미 보낸 사건이 화면에 몇 초 더 남아 있어도 다시 싣지 않는다.
/// - 상태는 턴 시점에 아직 켜져 있으면 다시 싣는다(`repeated`). 끝난 뒤에 한 번 보냈으면 다시 싣지 않는다.
/// - 개수·우선순위·바이트 한도는 공개 열쇠를 아는 `ObservationContract` 가 자른다.
///
/// 사진·좌표·임베딩은 여기 들어오지 않는다. 열쇠와 시간뿐이다.
nonisolated struct ObservationBuffer: Sendable {
    static let maxAge: TimeInterval = 20
    /// 이보다 짧게 끊겼다 다시 보이면 같은 일로 본다(분석 간격 0.1~0.5초 + 여유).
    static let continuityGap: TimeInterval = 1.5
    /// 턴 시점에 이만큼 안쪽에서 봤으면 "아직 켜져 있음"으로 본다(메인으로 보내는 간격 0.5초 + 여유).
    static let stillOnTolerance: TimeInterval = 1.0

    private struct Entry: Sendable {
        var item: ObservationItem
        var occurrence: Int
        var lastSeen: Date
    }

    private struct SentRecord: Sendable {
        let occurrence: Int
        /// 보낼 때 아직 켜져 있었나. 끝난 뒤에 보냈으면 같은 일을 다시 보내지 않는다.
        let whileOn: Bool
    }

    private var entries: [String: Entry] = [:]
    private var sent: [String: SentRecord] = [:]
    private var nextOccurrence = 0

    init() {}

    var isEmpty: Bool { entries.isEmpty }
    var count: Int { entries.count }

    mutating func ingest(_ snapshot: ObservationSnapshot) {
        for item in snapshot.items { ingest(item) }
    }

    mutating func ingest(_ item: ObservationItem) {
        guard !item.internalKey.isEmpty else { return }
        if var entry = entries[item.internalKey],
           item.observedAt.timeIntervalSince(entry.lastSeen) <= Self.continuityGap {
            let keptCount = [entry.item.detail.count, item.detail.count].compactMap { $0 }.max()
            var detail = item.detail
            detail.count = keptCount
            entry.item = ObservationItem(
                internalKey: item.internalKey,
                duration: max(entry.item.duration, item.duration),
                observedAt: max(entry.item.observedAt, item.observedAt),
                kind: item.kind,
                detail: detail
            )
            entry.lastSeen = max(entry.lastSeen, item.observedAt)
            entries[item.internalKey] = entry
        } else {
            nextOccurrence += 1
            entries[item.internalKey] = Entry(item: item, occurrence: nextOccurrence, lastSeen: item.observedAt)
        }
    }

    /// 이번 턴에 실을 후보를 꺼낸다. 가장 최근 것이 앞.
    mutating func drainForTurn(now: Date = Date()) -> [DrainedObservation] {
        var out: [DrainedObservation] = []
        for (key, entry) in entries {
            let ago = max(0, now.timeIntervalSince(entry.lastSeen))
            if ago > Self.maxAge {
                entries[key] = nil
                sent[key] = nil
                continue
            }
            let stillOn = ago <= Self.stillOnTolerance
            let previous = sent[key].flatMap { $0.occurrence == entry.occurrence ? $0 : nil }
            switch entry.item.kind {
            case .event:
                guard previous == nil else { continue }
                out.append(DrainedObservation(item: entry.item, ago: ago, repeated: false))
                sent[key] = SentRecord(occurrence: entry.occurrence, whileOn: false)
            case .state:
                if let previous, !previous.whileOn { continue }
                out.append(DrainedObservation(item: entry.item, ago: ago, repeated: previous != nil && stillOn))
                sent[key] = SentRecord(occurrence: entry.occurrence, whileOn: stillOn)
            }
        }
        return out.sorted {
            if $0.ago != $1.ago { return $0.ago < $1.ago }
            return $0.item.internalKey < $1.item.internalKey
        }
    }

    /// 카메라를 끄거나 여러 사람이 보이면 모아 둔 것을 전부 버린다.
    mutating func reset() {
        entries.removeAll()
        sent.removeAll()
    }

    /// 꺼내지 않고 들여다본다(캐릭터가 먼저 반응할 행동을 고를 때). 보낸 표시를 남기지 않는다.
    func peek(now: Date = Date()) -> [DrainedObservation] {
        entries.values
            .map { DrainedObservation(item: $0.item, ago: max(0, now.timeIntervalSince($0.lastSeen)), repeated: false) }
            .filter { $0.ago <= Self.maxAge }
            .sorted { $0.ago < $1.ago }
    }
}
