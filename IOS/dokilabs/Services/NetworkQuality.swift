import Combine
import Foundation
import Network

/// 지금 회선으로 어느 화질을 받을지 정한다.
///
/// 서버는 영상마다 화질 목록(`variants`)을 내려준다.
///
///     original   원본 화질 (편당 10~40MB)
///     standard   압축본   (편당 2~13MB, 눈으로 구분 어려움)
///
/// 한 편이 15초라 재생 도중에 화질을 바꿀 일은 없다. **다음 영상을 받을 때** 판단을
/// 반영하면 충분하다(도중 전환은 파일을 새로 열어야 해서 오히려 화면이 멈춘다).
@MainActor
final class NetworkQuality: ObservableObject {
    enum Level {
        /// 넉넉한 회선. 원본 화질을 받는다.
        case high
        /// 셀룰러이거나 측정값이 낮다. 압축본을 받는다.
        case standard
    }

    static let shared = NetworkQuality()

    @Published private(set) var level: Level = .standard

    private let monitor = NWPathMonitor()
    /// 최근 다운로드 속도(Mbps)의 지수평균. 0이면 아직 측정 전이다.
    private var measured: Double = 0

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in self?.apply(path) }
        }
        monitor.start(queue: DispatchQueue(label: "network-quality"))
    }

    private func apply(_ path: NWPath) {
        // 측정값이 있으면 그쪽이 우선이다. Wi-Fi 라도 느릴 수 있다.
        guard measured == 0 else { return }
        level = (path.usesInterfaceType(.wifi) && !path.isExpensive) ? .high : .standard
    }

    /// 다운로드 한 건이 끝날 때마다 부른다. 바이트와 걸린 시간으로 속도를 갱신한다.
    ///
    /// 0.2초 미만은 버린다 — 캐시에 있던 파일이면 순식간에 끝나서 "수백 Mbps" 같은
    /// 값이 나오고, 그걸 믿으면 회선이 나빠도 계속 원본을 받게 된다.
    func record(bytes: Int, seconds: TimeInterval) {
        guard seconds > 0.2, bytes > 0 else { return }
        let mbps = Double(bytes) * 8 / seconds / 1_000_000
        measured = measured == 0 ? mbps : measured * 0.7 + mbps * 0.3
        updateLevel()
    }

    /// 재생이 끊겼을 때. 측정은 좋게 나왔어도 실제로 못 따라간 것이므로 바로 낮춘다.
    func penalize() {
        measured = measured == 0 ? 2 : measured * 0.5
        updateLevel()
    }

    /// 경계에서 오르내리지 않도록 올릴 때와 내릴 때 기준을 다르게 둔다.
    ///
    /// **웬만하면 원본을 쓴다.** 앞부분만 미리 받는 구조라 원본을 골라도 넘길 때
    /// 버려지는 양이 작다(편당 1.2MB). 그래서 내리는 기준을 낮게 잡아, 정말 느릴
    /// 때만 압축본으로 떨어진다.
    private func updateLevel() {
        switch level {
        case .high where measured < 4:
            level = .standard
        case .standard where measured > 7:
            level = .high
        default:
            break
        }
    }
}
