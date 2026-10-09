// 폰의 상태를 동작 센서로 읽는다. 위치는 보지 않는다. 권한이 필요 없는 기기 동작(device motion)만 쓴다.
//   폰을 눕혀 둠 · 폰이 많이 흔들림
// 앱 이식본: ondevice-observation-handoff/ios-lab/ObservationLab/MotionListener.swift (2026-10-09).
// 바꾼 것: "늦은 밤(late-night)" 은 관찰이 아니라 시계라서 관찰 계약 v1 에서 뺐다 → 여기서도 내지 않는다.
import CoreMotion
import Foundation

nonisolated final class PhoneMotionListener: @unchecked Sendable {
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private let lock = NSLock()
    private var gravityZ = 0.0
    private var accel: [Double] = []      // 최근 2초의 움직임 크기 (중력 뺀 것, g)

    init() {
        queue.maxConcurrentOperationCount = 1
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 0.1
        manager.startDeviceMotionUpdates(to: queue) { [weak self] d, _ in
            guard let self, let d else { return }
            let a = d.userAcceleration
            self.lock.lock()
            self.gravityZ = d.gravity.z
            self.accel.append((a.x * a.x + a.y * a.y + a.z * a.z).squareRoot())
            if self.accel.count > 20 { self.accel.removeFirst() }
            self.lock.unlock()
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        lock.lock()
        gravityZ = 0
        accel = []
        lock.unlock()
    }

    func current() -> [(key: String, text: String)] {
        lock.lock()
        let z = gravityZ, a = accel
        lock.unlock()
        var out: [(key: String, text: String)] = []
        if abs(z) > 0.9 { out.append(("phone-flat", "폰을 눕혀 둠")) }
        if a.count >= 10 {
            let mean = a.reduce(0, +) / Double(a.count)
            if mean > 0.12 { out.append(("phone-shake", "폰이 많이 흔들림")) }
        }
        return out
    }
}
