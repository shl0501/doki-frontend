import SwiftUI

/// 쇼츠 하단의 재생 진행 막대.
///
/// 평소에는 머리카락처럼 얇게 두고, 손을 대면 두꺼워지면서 시간을 보여 준다.
/// 화면을 가리지 않으면서도 잡기는 쉬워야 해서, **보이는 두께와 잡히는 두께를
/// 따로 둔다**(막대는 3pt, 터치 영역은 24pt).
struct VideoScrubBar: View {
    let current: TimeInterval
    let duration: TimeInterval
    /// 손을 댄 순간. 재생을 멈추라고 알린다.
    let onBegin: () -> Void
    /// 손을 떼는 순간. 그 위치로 이동하라고 알린다.
    let onCommit: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var dragRatio: Double = 0

    private var ratio: Double {
        guard duration > 0 else { return 0 }
        return isDragging ? dragRatio : min(max(current / duration, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.25))
                    .frame(height: isDragging ? 6 : 3)

                Capsule()
                    .fill(.white)
                    .frame(width: max(width * ratio, 0), height: isDragging ? 6 : 3)

                // 잡고 있을 때만 손잡이를 보여 준다. 평소엔 화면을 가리지 않게 숨긴다.
                if isDragging {
                    Circle()
                        .fill(.white)
                        .frame(width: 14, height: 14)
                        .offset(x: max(width * ratio - 7, -7))
                        .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())          // 얇아도 24pt 전체가 잡히게
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            onBegin()
                        }
                        dragRatio = min(max(value.location.x / width, 0), 1)
                    }
                    .onEnded { _ in
                        onCommit(dragRatio * duration)
                        isDragging = false
                    }
            )
            .animation(.easeOut(duration: 0.15), value: isDragging)
        }
        .frame(height: 24)
        .overlay(alignment: .top) {
            if isDragging {
                Text("\(timeLabel(dragRatio * duration)) / \(timeLabel(duration))")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.55), in: Capsule())
                    .offset(y: -30)
                    .transition(.opacity)
            }
        }
    }

    private func timeLabel(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
