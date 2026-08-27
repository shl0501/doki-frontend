import SwiftUI

/// 통화 중에 세트(단계)를 갈아입는 시트.
///
/// 단계마다 의상·장소가 통째로 다르다. 미리보기를 그대로 틀되 **서버가 준 이름**을
/// 함께 붙인다 — 눈으로 보고 고르면서 "특전" 같은 자리도 알아볼 수 있어야 한다.
/// 이름을 앱에 박아 두던 시절에는 항목이 3개뿐이라 이하은의 특전은 이름이 없었다.
///
/// 여자친구가 되면 단계는 더 이상 '도전할 관문'이 아니라 '오늘 어디서 만날까'라서
/// 통화 전에 고르게 하지 않고 여기로 옮겼다. 통화하다 마음이 바뀌면 그 자리에서 바꾼다.
struct WardrobeSheet: View {
    let character: Character
    let stages: [CallStageOption]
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
        .onAppear { centered = current ?? stages.first?.index }
    }

    private var carousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Self.spacing) {
                ForEach(stages) { option in
                    card(option)
                        // 가운데를 벗어난 카드는 물러나 있게 해 초점을 하나로 묶는다.
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.88)
                                .opacity(phase.isIdentity ? 1 : 0.55)
                        }
                        .id(option.index)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, (UIScreen.main.bounds.width - Self.cardWidth) / 2, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centered, anchor: .center)
        .frame(height: Self.cardHeight + 12)
    }

    private func card(_ option: CallStageOption) -> some View {
        let isCurrent = option.index == current
        let isCentered = option.index == centered

        return Button {
            // 지금 입고 있는 걸 다시 고르면 아무 일도 없다. 새로 받아 올 이유가 없다.
            guard !isCurrent, option.unlocked else { return }
            onPick(option.index)
        } label: {
            ZStack(alignment: .bottom) {
                // 가운데 카드만 튼다. 셋을 동시에 틀면 통화 영상과 디코더를 다툰다.
                if let url = option.preview {
                    RemoteVideoPlayerView(videoURL: url, isPlaying: isCentered, isMuted: true)
                } else {
                    // 미리보기가 아직 없는 단계. 다른 단계 영상을 이 단계인 척 틀지 않는다.
                    RemoteCharacterImage(character: character, url: nil)
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.75)],
                    startPoint: .center, endPoint: .bottom
                )

                VStack(spacing: 6) {
                    // 이름은 서버가 준다. 특전은 따로 표시해 눈에 띄게 한다.
                    Text(option.label)
                        .font(.app(13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if !option.unlocked {
                        Label("잠김", systemImage: "lock.fill")
                            .font(.app(11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    } else if isCurrent {
                        Text("지금 이것")
                        .font(.app(11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                            .background(.black.opacity(0.5), in: Capsule())
                            .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1) }
                    } else if option.isBonus {
                        Text("특전")
                            .font(.app(11, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .frame(height: 22)
                            .background(AppTheme.callGreen, in: Capsule())
                    }
                }
                .padding(.bottom, 12)
            }
            .frame(width: Self.cardWidth, height: Self.cardHeight)
            // 잠긴 카드는 눌리지 않게 눕힌다. 감추지 않는 이유는 "다음에 열린다"가
            // 보이는 편이 아무것도 없는 것보다 낫기 때문이다.
            .saturation(option.unlocked ? 1 : 0)
            .opacity(option.unlocked ? 1 : 0.5)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isCurrent ? AppTheme.callGreen : .white.opacity(0.18),
                            lineWidth: isCurrent ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(!option.unlocked)
    }
}
