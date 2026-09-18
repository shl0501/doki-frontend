import SwiftUI

/// 통화 중에 세트(단계)를 갈아입는 시트.
///
/// 단계마다 의상·장소가 통째로 다르다. **사진 한 장으로 고른다** — 글자는 두지
/// 않는다. "썸타는 중" 같은 이름은 지금 뭘 고르는지 설명해 주지 못하고, 눈으로
/// 보면 바로 아는 것을 말로 덮을 뿐이다.
///
/// 영상이 아니라 사진인 이유는 디코더다. 카드 여러 장이 동시에 뜨는 자리라
/// 영상을 틀면 통화 영상과 다툰다.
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
            // 제목도 두지 않는다. 사진만 늘어놓으면 무엇을 하는 자리인지 바로 보인다.
            Spacer(minLength: 18)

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
            ZStack {
                if let url = option.photo ?? option.preview {
                    RemoteCharacterImage(character: character, url: url)
                } else {
                    // 그 단계 사진이 아직 없다. 다른 단계 것을 이 단계인 척 보여 주지 않는다.
                    RemoteCharacterImage(character: character, url: nil)
                }

                if !option.unlocked {
                    Color.black.opacity(0.45)
                    Image(systemName: "lock.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .frame(width: Self.cardWidth, height: Self.cardHeight)
            // 잠긴 카드는 눌리지 않게 눕힌다. 감추지 않는 이유는 "다음에 열린다"가
            // 보이는 편이 아무것도 없는 것보다 낫기 때문이다.
            .saturation(option.unlocked ? 1 : 0)
            .opacity(option.unlocked ? 1 : 0.5)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isCurrent ? AppTheme.romancePink : .white.opacity(0.18),
                            lineWidth: isCurrent ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(!option.unlocked)
    }
}
