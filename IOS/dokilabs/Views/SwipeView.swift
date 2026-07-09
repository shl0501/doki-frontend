import SwiftUI

struct SwipeView: View {
    let onProfile: (Character) -> Void
    let onChat: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var imageIndex = 0
    @State private var swipeCards = AppMedia.vivianSwipeCards.shuffled()
    @State private var dragOffset: CGSize = .zero
    @State private var swipeDirection: SwipeDirection?

    private enum SwipeDirection {
        case left, right
    }

    private var character: Character {
        SampleData.character(named: "Vivian")
    }

    private var currentImageName: String {
        swipeCards[imageIndex % swipeCards.count].image
    }

    var body: some View {
        GeometryReader { geo in
            swipeCard(size: geo.size)
        }
        .background(.black)
    }

    private func swipeCard(size: CGSize) -> some View {
        ZStack(alignment: .bottom) {
            Image(currentImageName)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.92), .black.opacity(0.25), .clear],
                        startPoint: .bottom,
                        endPoint: .center
                    )
                    .allowsHitTesting(false)
                }
                .offset(x: dragOffset.width, y: dragOffset.height * 0.1)
                .rotationEffect(.degrees(Double(dragOffset.width / 15)))
                .opacity(swipeDirection == nil ? 1 : 0)
                .animation(swipeDirection == nil ? .default : .easeOut(duration: 0.3), value: swipeDirection)
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            dragOffset = value.translation
                        }
                        .onEnded { value in
                            if abs(value.translation.width) > 80 {
                                advance(value.translation.width < 0 ? .left : .right)
                            } else {
                                withAnimation(.spring(response: 0.35)) {
                                    dragOffset = .zero
                                }
                            }
                        }
                )

            if abs(dragOffset.width) > 20 || swipeDirection != nil {
                Text("NOPE")
                    .font(.app(18, weight: .bold))
                    .foregroundStyle(.pink.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.pink.opacity(0.8), lineWidth: 2)
                    }
                    .rotationEffect(.degrees(dragOffset.width < 0 || swipeDirection == .left ? 12 : -12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: dragOffset.width < 0 ? .topLeading : .topTrailing)
                    .padding(24)
                    .opacity(min(abs(dragOffset.width) / 80, 1))
                    .allowsHitTesting(false)
            }

            infoPanel
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private var infoPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(character.name)
                .font(.app(28, weight: .bold))
                .foregroundStyle(.white)

            Button { onVideoCall(character) } label: {
                Label("영상통화하기", systemImage: "video.fill")
                    .font(.app(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .shadow(color: AppTheme.callGreen.opacity(0.25), radius: 6, y: 2)
            }
            .buttonStyle(.plain)
            .padding(.top, 12)

            HStack(spacing: 10) {
                Button { onChat(character) } label: {
                    Label("채팅하기", systemImage: "message.fill")
                        .font(.app(11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(.white.opacity(0.18), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.28), lineWidth: 1) }
                }
                .buttonStyle(.plain)

                Button { onProfile(character) } label: {
                    Label("프로필 보기", systemImage: "person.fill")
                        .font(.app(11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(.white.opacity(0.18), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.28), lineWidth: 1) }
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func advance(_ direction: SwipeDirection) {
        swipeDirection = direction
        withAnimation(.easeOut(duration: 0.25)) {
            dragOffset = CGSize(width: direction == .left ? -500 : 500, height: 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            imageIndex = (imageIndex + 1) % swipeCards.count
            swipeDirection = nil
            dragOffset = .zero
        }
    }
}
