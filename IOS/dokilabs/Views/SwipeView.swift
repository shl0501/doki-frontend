import SwiftUI

struct SwipeView: View {
    let onProfile: (Character) -> Void
    let onChat: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var imageIndex = 0
    @State private var swipeCards = AppMedia.vivianSwipeCards.shuffled()
    @State private var expanded = false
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

    private var currentCaption: String {
        swipeCards[imageIndex % swipeCards.count].caption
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

            Text("@\(character.handle)")
                .font(.app(14))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 4)
                .padding(.bottom, 12)

            Text(currentCaption)
                .font(.app(13))
                .foregroundStyle(.white)
                .lineLimit(expanded ? nil : 2)
                .lineSpacing(4)
                .id(imageIndex)
                .animation(.easeInOut(duration: 0.2), value: imageIndex)

            Button(expanded ? "접기" : "더보기") {
                expanded.toggle()
            }
            .font(.app(12))
            .foregroundStyle(.white.opacity(0.5))
            .padding(.top, 4)

            HStack(spacing: 16) {
                stat(value: character.followers, label: "팔로워")
                stat(value: "\(character.posts)", label: "게시글")
            }
            .padding(.vertical, 16)

            Button { onVideoCall(character) } label: {
                Label("영상통화하기", systemImage: "video.fill")
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .shadow(color: AppTheme.callGreen.opacity(0.30), radius: 10, y: 4)
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                Button { onChat(character) } label: {
                    Label("채팅하기", systemImage: "message.fill")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(.white.opacity(0.2), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1) }
                }
                .buttonStyle(.plain)

                Button { onProfile(character) } label: {
                    Label("프로필 보기", systemImage: "person.fill")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(.white.opacity(0.2), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1) }
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(value: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(value)
                .font(.app(14, weight: .bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.app(11))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private func advance(_ direction: SwipeDirection) {
        swipeDirection = direction
        withAnimation(.easeOut(duration: 0.25)) {
            dragOffset = CGSize(width: direction == .left ? -500 : 500, height: 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            imageIndex = (imageIndex + 1) % swipeCards.count
            expanded = false
            swipeDirection = nil
            dragOffset = .zero
        }
    }
}
