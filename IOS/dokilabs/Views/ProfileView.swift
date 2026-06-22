import SwiftUI

struct ProfileView: View {
    let character: Character
    let onBack: () -> Void

    @State private var profileTab: ProfileTab = .posts
    @State private var scrollOffset: CGFloat = 0

    private enum ProfileTab: String, CaseIterable {
        case posts = "게시글"
        case highlights = "하이라이트"
    }

    private var overlayOpacity: Double {
        min(Double(scrollOffset / 300), 0.8)
    }

    var body: some View {
        ZStack(alignment: .top) {
            CharacterArtwork(character: character)
                .ignoresSafeArea()

            Color.black.opacity(overlayOpacity)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()
            }
            .zIndex(2)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 260)

                    HStack(alignment: .center) {
                        CharacterArtwork(character: character, isCircle: true)
                            .frame(width: 72, height: 72)
                            .overlay {
                                Circle().stroke(.white.opacity(0.6), lineWidth: 2.5)
                            }

                        Spacer()

                        HStack(spacing: 8) {
                            glassButton("팔로잉")
                            glassButton("채팅", icon: "message.fill")
                            Button {} label: {
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(.white.opacity(0.15), in: Circle())
                                    .overlay { Circle().stroke(.white.opacity(0.5), lineWidth: 1.5) }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)

                    VStack(alignment: .leading, spacing: 0) {
                        Text(character.name)
                            .font(.app(22, weight: .bold))
                            .foregroundStyle(.white)
                        Text("@\(character.handle)")
                            .font(.app(13))
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.top, 4)
                            .padding(.bottom, 16)

                        HStack(spacing: 24) {
                            profileStat(value: character.followers, label: "팔로워")
                            profileStat(value: "\(character.posts)", label: "게시글")
                            profileStat(value: "17.2만", label: "좋아요")
                        }
                        .padding(.bottom, 16)

                        ExpandableBioText(text: character.desc, lightStyle: true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)

                    HStack(spacing: 4) {
                        ForEach(ProfileTab.allCases, id: \.self) { tab in
                            Button {
                                profileTab = tab
                            } label: {
                                Text(tab.rawValue)
                                    .font(.app(13, weight: .bold))
                                    .foregroundStyle(profileTab == tab ? .white : .white.opacity(0.4))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        profileTab == tab ? Color.white.opacity(0.25) : Color.clear,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(.black.opacity(0.4), in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(0..<12, id: \.self) { slot in
                            CharacterArtwork(
                                character: character,
                                cornerRadius: 14
                            )
                            .aspectRatio(1, contentMode: .fill)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .opacity(slot.isMultiple(of: 2) ? 1 : 0.85)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ScrollOffsetKey.self,
                            value: proxy.frame(in: .named("profileScroll")).minY
                        )
                    }
                )
            }
            .coordinateSpace(name: "profileScroll")
            .onPreferenceChange(ScrollOffsetKey.self) { value in
                scrollOffset = max(0, -value)
            }
        }
        .background(.black)
    }

    private func glassButton(_ title: String, icon: String? = nil) -> some View {
        Button {} label: {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.app(13, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, icon == nil ? 20 : 14)
            .frame(height: 36)
            .background(.white.opacity(icon == nil ? 0.25 : 0.15), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.5), lineWidth: 1.5) }
        }
        .buttonStyle(.plain)
    }

    private func profileStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.app(16, weight: .bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.app(11))
                .foregroundStyle(.white.opacity(0.6))
        }
    }
}

private struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
