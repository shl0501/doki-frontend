import SwiftUI

/// 통화 중에 세트(단계)를 갈아입는 시트.
///
/// 단계마다 의상·장소가 통째로 다른데 그걸 부를 이름이 데이터에 없다. 그래서
/// 이름 대신 **그 단계의 미리보기를 그대로 튼다** — 눈으로 보고 고르는 편이
/// "단계 2" 같은 번호보다 정확하다.
///
/// 여자친구가 되면 단계는 더 이상 '도전할 관문'이 아니라 '오늘 어디서 만날까'라서
/// 통화 전에 고르게 하지 않고 여기로 옮겼다. 통화하다 마음이 바뀌면 그 자리에서 바꾼다.
struct WardrobeSheet: View {
    let character: Character
    let stages: [Int]
    let previews: [Int: URL]
    let current: Int?
    let onPick: (Int) -> Void

    /// 가운데 온 카드. 스크롤이 멈춘 자리가 곧 고른 것이다.
    @State private var centered: Int?

    private static let cardWidth: CGFloat = 132
    private static let cardHeight: CGFloat = 212
    private static let spacing: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("어디서 만날까요?")
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 14)

            carousel

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.1))
        .onAppear { centered = current ?? stages.first }
    }

    private var carousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Self.spacing) {
                ForEach(stages, id: \.self) { index in
                    card(index)
                        // 가운데를 벗어난 카드는 물러나 있게 해 초점을 하나로 묶는다.
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.88)
                                .opacity(phase.isIdentity ? 1 : 0.55)
                        }
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, (UIScreen.main.bounds.width - Self.cardWidth) / 2, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centered, anchor: .center)
        .frame(height: Self.cardHeight + 12)
    }

    private func card(_ index: Int) -> some View {
        let isCurrent = index == current
        let isCentered = index == centered

        return Button {
            // 지금 입고 있는 걸 다시 고르면 아무 일도 없다. 새로 받아 올 이유가 없다.
            guard !isCurrent else { return }
            onPick(index)
        } label: {
            ZStack(alignment: .bottom) {
                // 가운데 카드만 튼다. 셋을 동시에 틀면 통화 영상과 디코더를 다툰다.
                if let url = previews[index] {
                    RemoteVideoPlayerView(videoURL: url, isPlaying: isCentered, isMuted: true)
                } else {
                    // 미리보기가 아직 없는 단계. 다른 단계 영상을 이 단계인 척 틀지 않는다.
                    RemoteCharacterImage(character: character, url: nil)
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.75)],
                    startPoint: .center, endPoint: .bottom
                )

                if isCurrent {
                    Text("지금 이것")
                        .font(.app(11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.black.opacity(0.5), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1) }
                        .padding(.bottom, 12)
                }
            }
            .frame(width: Self.cardWidth, height: Self.cardHeight)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isCurrent ? AppTheme.callGreen : .white.opacity(0.18),
                            lineWidth: isCurrent ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
    }
}
