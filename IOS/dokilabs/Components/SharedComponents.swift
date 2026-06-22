import SwiftUI

struct CharacterArtwork: View {
    let character: Character
    var cornerRadius: CGFloat = 0
    var isCircle = false

    var body: some View {
        Group {
            if isCircle {
                Circle().fill(gradient)
            } else {
                Rectangle().fill(gradient)
            }
        }
        .overlay {
            Text(String(character.name.prefix(1)))
                .font(.app(28, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
        }
        .clipShape(isCircle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: cornerRadius)))
    }

    private var gradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hue: character.hue, saturation: 0.55, brightness: 0.85),
                Color(hue: character.hue + 0.08, saturation: 0.7, brightness: 0.55),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct PostMediaPlaceholder: View {
    let slot: Int
    let character: Character

    var body: some View {
        CharacterArtwork(character: character, cornerRadius: 0)
            .overlay(alignment: .bottomLeading) {
                if slot > 0 {
                    Text("+\(slot)")
                        .font(.app(12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.black.opacity(0.35), in: Capsule())
                        .padding(10)
                }
            }
    }
}

struct ImageCarouselView: View {
    let slots: Int
    let character: Character

    @State private var index = 0

    var body: some View {
        if slots == 0 {
            EmptyView()
        } else {
            TabView(selection: $index) {
                ForEach(0..<slots, id: \.self) { slot in
                    PostMediaPlaceholder(slot: slot, character: character)
                        .tag(slot)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: slots > 1 ? .automatic : .never))
            .frame(height: 220)
        }
    }
}

struct PostCardView: View {
    let post: Post
    let character: Character
    let onLike: () -> Void
    let onProfile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onProfile) {
                    CharacterArtwork(character: character, isCircle: true)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)

                Button(action: onProfile) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(post.characterName)
                            .font(.app(13, weight: .semibold))
                            .foregroundStyle(AppTheme.primaryText)
                        Text("조용한 업데이트 · \(post.time)")
                            .font(.app(11))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if let text = post.text {
                Text(text)
                    .font(.app(14))
                    .foregroundStyle(Color(red: 0.15, green: 0.17, blue: 0.20))
                    .lineSpacing(4)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            if post.imageSlots > 0 {
                ImageCarouselView(slots: post.imageSlots, character: character)
            }

            HStack(spacing: 12) {
                Button(action: onLike) {
                    Image(systemName: post.liked ? "heart.fill" : "heart")
                        .font(.system(size: 24))
                        .foregroundStyle(post.liked ? .pink : AppTheme.primaryText)
                }
                .buttonStyle(.plain)

                Text("\(post.displayLikes)")
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(AppTheme.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppTheme.border)
                .frame(height: 1)
        }
    }
}

struct TopIconButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.secondaryText)
                Text(title)
                    .font(.app(12, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
            }
            .frame(width: 54, height: 34)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

struct CustomBottomBar: View {
    @Binding var activeTab: NavTab
    let isVisible: Bool
    let onSelect: (NavTab) -> Void

    var body: some View {
        if isVisible {
            HStack(spacing: 0) {
                ForEach(NavTab.allCases) { tab in
                    Button {
                        onSelect(tab)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(activeTab == tab ? .white : AppTheme.secondaryText)
                                .frame(width: 40, height: 32)
                                .background(
                                    activeTab == tab ? AppTheme.primaryText : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 12)
                                )

                            Text(tab.title)
                                .font(.app(9, weight: .semibold))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(activeTab == tab ? AppTheme.primaryText : AppTheme.secondaryText)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .stroke(AppTheme.border, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.07), radius: 10, y: 4)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .padding(.top, 8)
            .background(AppTheme.background)
        }
    }
}

struct ExpandableBioText: View {
    let text: String
    var lightStyle = false

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.app(12))
                .foregroundStyle(lightStyle ? .white.opacity(0.7) : AppTheme.secondaryText)
                .lineLimit(expanded ? nil : 2)
                .lineSpacing(3)

            Button(expanded ? "줄이기" : "더보기") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expanded.toggle()
                }
            }
            .font(.app(12))
            .foregroundStyle(lightStyle ? .white.opacity(0.45) : AppTheme.secondaryText)
        }
    }
}

struct BackCircleButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
                .frame(width: 36, height: 36)
                .background(AppTheme.mutedFill, in: Circle())
        }
        .buttonStyle(.plain)
    }
}

private struct AnyShape: Shape {
    private let pathBuilder: (CGRect) -> Path

    init<S: Shape>(_ shape: S) {
        pathBuilder = { rect in shape.path(in: rect) }
    }

    func path(in rect: CGRect) -> Path {
        pathBuilder(rect)
    }
}
