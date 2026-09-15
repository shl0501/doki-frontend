import Foundation
import Synchronization

/// 마이크로 들어오는 소리의 크기.
///
/// `SpeechActivity` 가 **스피커로 나가는** 소리를 재는 것과 짝이다. 이쪽은 **들어오는**
/// 소리를 재고, 그걸로 "사용자가 말하기 시작했나 / 말을 마쳤나" 를 판정한다(`VoiceGate`).
///
/// 쓰는 쪽은 `CallAudioDevice` 의 입력 탭 — **실시간 오디오 스레드**다. 거기서는 할당도
/// 락도 안 된다. 그래서 오가는 것은 원자 정수 하나뿐이고, 문턱 판단은 읽는 쪽이 한다.
///
/// ## 왜 "최근 최대값" 인가
///
/// 마지막 값 하나만 남기면 읽는 주기(0.1초) 사이에 지나간 봉우리를 놓친다. 말은 짧은
/// 봉우리로 시작하는 일이 잦아서, 그 한 번을 놓치면 문이 늦게 열린다. 그래서 **읽을 때
/// 비우는 최대값**으로 둔다 — 한 번 읽으면 그 창(窓)에서 가장 컸던 소리를 준다.
final class MicActivity: Sendable {
    static let shared = MicActivity()
    private init() {}

    /// 마지막으로 읽은 뒤의 최대 RMS(int16 눈금). 읽으면 0 으로 비워진다.
    private let peak = Atomic<UInt64>(0)
    /// 탭이 살아 있는지 보는 진단용 계수기.
    private let frames = Atomic<UInt64>(0)

    /// 오디오 스레드에서 부른다. 정수 비교와 저장뿐이다.
    func note(rms: Double) {
        frames.wrappingAdd(1, ordering: .relaxed)
        let v = UInt64(max(0, rms))
        // 경합해도 손해가 없다 — 둘 다 크면 둘 중 하나가 남고, 다음 창에서 또 잰다.
        if v > peak.load(ordering: .relaxed) {
            peak.store(v, ordering: .relaxed)
        }
    }

    /// 지난 창에서 가장 컸던 소리(int16 RMS). 읽으면 창이 새로 시작한다.
    func drainPeak() -> Double {
        Double(peak.exchange(0, ordering: .relaxed))
    }

    /// 탭이 돌기는 하는가. 0 이면 회선이 아직 안 섰거나 녹음 경로가 죽은 것이다.
    var frameCount: UInt64 { frames.load(ordering: .relaxed) }
}
