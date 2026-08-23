import Foundation
import Synchronization

/// 지금 실제로 소리가 나고 있는가.
///
/// 예전에는 답변 글자 수로 발화 길이를 추정했다. 추정이 빗나가면 입이 먼저 닫히거나
/// 소리가 끝난 뒤에도 계속 움직였다. 추정할 이유가 없다 — 스피커로 나갈 PCM 을
/// `PlaybackOnlyAudioDevice` 가 이미 손에 쥐고 있으니 그걸 재면 된다.
///
/// 쓰는 쪽은 **실시간 오디오 스레드**다. 거기서는 할당도 락도 안 된다 — 하나라도
/// 어긋나면 소리가 끊긴다. 그래서 오가는 건 원자 정수 하나뿐이고, 판단(hysteresis)은
/// 읽는 쪽에서 한다.
final class SpeechActivity: Sendable {
    static let shared = SpeechActivity()

    /// 마지막으로 소리가 났던 시각(uptime 나노초). 0 이면 아직 한 번도 안 났다.
    private let lastLoud = Atomic<UInt64>(0)

    /// 조용해지고 이만큼은 지나야 "말이 끝났다"고 본다.
    ///
    /// 말에는 단어 사이 빈틈이 있다. 그걸 그대로 따르면 입이 20ms 단위로 파닥거린다.
    /// 그래서 비대칭이다 — 열 때는 즉시, 닫을 때는 이만큼 기다린다.
    private static let hangoverNanos: UInt64 = 250_000_000

    private init() {}

    // 진단용. 오디오 스레드가 정말 도는지, 크기가 얼마나 나오는지 보려는 것이다.
    private let renders = Atomic<UInt64>(0)
    private let peakRms = Atomic<UInt64>(0)

    /// 오디오 스레드에서 부른다. 정수 저장뿐이다.
    func noteRender(rms: Double) {
        renders.wrappingAdd(1, ordering: .relaxed)
        let v = UInt64(max(0, rms))
        if v > peakRms.load(ordering: .relaxed) { peakRms.store(v, ordering: .relaxed) }
    }

    /// 진단 스냅샷. 읽고 최대값은 리셋한다.
    func drain() -> (renders: UInt64, peak: UInt64) {
        let r = renders.load(ordering: .relaxed)
        let p = peakRms.exchange(0, ordering: .relaxed)
        return (r, p)
    }

    /// 오디오 스레드에서 부른다. 여기서 하는 일은 정수 저장 하나뿐이어야 한다.
    func noteLoud() {
        lastLoud.store(DispatchTime.now().uptimeNanoseconds, ordering: .relaxed)
    }

    // 소리가 **나기 전에** 입을 여는 장치.
    //
    // 조각을 가져가는 시점과 그게 화면에 뜨는 시점 사이에는 플레이어의 버퍼만큼
    // (지금 1초) 간격이 있다. 소리를 듣고 나서 열면 딱 그만큼 늦는다.
    //
    // 다행히 말이 나올 걸 **미리 안다** — 발화를 요청하는 건 앱 자신이다.
    // 요청하는 순간 열어 두고, 소리가 실제로 오면 그때부터는 소리를 따른다.
    private let expectFrom = Atomic<UInt64>(0)
    private let expectUntil = Atomic<UInt64>(0)

    /// 곧 말이 나온다. 발화를 요청할 때 부른다.
    func expectSoon(within seconds: Double = 8) {
        let now = DispatchTime.now().uptimeNanoseconds
        endsAt.store(0, ordering: .relaxed)
        expectFrom.store(now, ordering: .relaxed)
        expectUntil.store(now + UInt64(seconds * 1_000_000_000), ordering: .relaxed)
    }

    /// 다리가 알려준 "소리가 끝나는 시각". 알 수 없으면 0.
    private let endsAt = Atomic<UInt64>(0)

    /// 화면이 조각을 그리기까지 걸리는 시간. 이만큼 **먼저** 닫아야 제때 닫힌다.
    ///
    /// 서버가 조각을 화면 1초 전에 내주므로 원래는 1.0 이다. 그런데 다리가 말하는
    /// "끝나는 시각"은 게이트웨이가 **당겨가기 시작한** 시각 기준이라, 실제로 귀에
    /// 닿는 소리는 WebRTC 지터 버퍼만큼 더 뒤다. 그만큼 빼 준다 — 0.9 로 뒀더니
    /// 입이 먼저 닫혔다.
    private static let bufferLeadNanos: UInt64 = 600_000_000

    /// 남은 발화 시간을 받아 적는다. 음수면 이미 끝난 것이다.
    func noteRemaining(_ seconds: Double) {
        let now = DispatchTime.now().uptimeNanoseconds
        let delta = seconds * 1_000_000_000
        endsAt.store(delta <= 0 ? now : now + UInt64(delta), ordering: .relaxed)
    }

    /// 지금 말하는 중인가. 메인에서 읽는다.
    var isSpeaking: Bool {
        let now = DispatchTime.now().uptimeNanoseconds
        let last = lastLoud.load(ordering: .relaxed)

        // 끝나는 시각을 알면 그게 정본이다. 버퍼만큼 앞당겨 닫는다 —
        // 소리가 멎는 걸 듣고 닫으면 화면에서는 그만큼 늦게 닫힌다.
        let end = endsAt.load(ordering: .relaxed)
        if end != 0 {
            if now + Self.bufferLeadNanos >= end { return false }
            return true
        }

        if last != 0, now >= last, now - last < Self.hangoverNanos { return true }
        // 요청은 해 뒀는데 아직 소리가 안 왔다. 그 사이에도 입은 열어 둔다.
        if now < expectUntil.load(ordering: .relaxed),
           last <= expectFrom.load(ordering: .relaxed) {
            return true
        }
        return false
    }
}
