import SwiftUI

/// 중요한 버튼이 눌렸다는 것을 짧게 보여 주는 공통 반응.
/// 레이아웃이나 기능은 바꾸지 않고, 누르는 동안만 살짝 작아졌다가 돌아온다.
struct SpringPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(
                .spring(response: 0.22, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

/// 사진 위 해시태그와 관계·스테이지 같은 짧은 정보 라벨의 공통 모양.
/// 버튼용 캡슐과 섞지 않는다 — 이 뷰는 누르지 않고 읽기만 하는 정보에만 쓴다.
struct AppTagChip: View {
    enum Style {
        /// 사진·영상 위: 충분히 어두운 유리판과 흰 테두리로 어떤 장면에서도 읽힌다.
        case glass
        /// 관계 달성처럼 특별한 상태: 서비스 프라이머리로 채운다.
        case accent
        /// 밝은 목록 위: 배경과 경계를 분리한 단색 칩.
        case light
    }

    let text: String
    var systemImage: String? = nil
    var style: Style = .glass
    var height: CGFloat = 24

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.app(12, weight: style == .accent ? .bold : .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 9)
        .frame(height: height)
        .background(background, in: Capsule())
        .overlay { Capsule().stroke(stroke, lineWidth: 1) }
        .shadow(color: shadow, radius: style == .accent ? 8 : 3, y: 2)
        .fixedSize()
    }

    private var foreground: Color {
        style == .light ? AppTheme.primaryText : .white
    }

    private var background: Color {
        switch style {
        case .glass: .black.opacity(0.58)
        case .accent: AppTheme.romancePink
        case .light: AppTheme.mutedFill
        }
    }

    private var stroke: Color {
        switch style {
        case .glass: .white.opacity(0.24)
        case .accent: .white.opacity(0.24)
        case .light: AppTheme.border
        }
    }

    private var shadow: Color {
        switch style {
        case .glass: .black.opacity(0.30)
        case .accent: AppTheme.romancePink.opacity(0.35)
        case .light: .clear
        }
    }
}

struct CharacterArtwork: View {
    let character: Character
    var cornerRadius: CGFloat = 0
    var isCircle = false
    var imageName: String?
    var useProfileImage = true

    private var resolvedImageName: String? {
        if let imageName {
            return imageName.isEmpty ? nil : imageName
        }
        guard useProfileImage else { return nil }
        return nil
    }

    var body: some View {
        Group {
            if let resolvedImageName {
                Image(resolvedImageName)
                    .resizable()
                    .scaledToFill()
            } else if isCircle {
                Circle().fill(gradient)
            } else {
                Rectangle().fill(gradient)
            }
        }
        .overlay {
            if resolvedImageName == nil {
                Text(String(character.name.prefix(1)))
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }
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

/// 서버 프로필 사진을 우선 쓰고, URL이 없거나 로딩 실패면 기존 CharacterArtwork로 폴백한다.
/// (URL이 도착하기 전에도 폴백이 보여서 화면이 비지 않는다)
struct RemoteCharacterImage: View {
    let character: Character
    let url: URL?
    var cornerRadius: CGFloat = 0
    var isCircle = false

    var body: some View {
        Group {
            if let url {
                // 직접 캐싱한다. AsyncImage 는 메모리 캐시가 없어 목록에서 셀이
                // 재사용될 때마다 빈칸부터 다시 그린다.
                CachedAsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    fallback
                }
            } else {
                fallback
            }
        }
        .clipShape(isCircle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: cornerRadius)))
    }

    private var fallback: some View {
        CharacterArtwork(
            character: character,
            cornerRadius: cornerRadius,
            isCircle: isCircle,
            useProfileImage: false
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
    let imageNames: [String]
    let character: Character
    var height: CGFloat = 220

    @State private var index = 0

    var body: some View {
        if imageNames.isEmpty {
            EmptyView()
        } else {
            TabView(selection: $index) {
                ForEach(Array(imageNames.enumerated()), id: \.offset) { offset, name in
                    Image(name)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .clipped()
                        .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: imageNames.count > 1 ? .automatic : .never))
            .frame(height: height)
            .padding(.bottom, imageNames.count > 1 ? 8 : 0)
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
                        Text(LocaleStore.text("조용한 업데이트 · {n}").replacingOccurrences(of: "{n}", with: "\(post.time)"))
                            .font(.app(12))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if let text = post.text, post.imageNames.isEmpty {
                Text(text)
                    .font(.app(14))
                    .foregroundStyle(Color(red: 0.15, green: 0.17, blue: 0.20))
                    .lineSpacing(4)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            if !post.imageNames.isEmpty {
                ImageCarouselView(imageNames: post.imageNames, character: character)
            }

            if let text = post.text, !post.imageNames.isEmpty {
                Text(text)
                    .font(.app(14))
                    .foregroundStyle(Color(red: 0.15, green: 0.17, blue: 0.20))
                    .lineSpacing(4)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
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

    /// 사진 위에 띄워 쓸 때 콘텐츠가 비워 둬야 하는 높이. 바 높이(48) + 숨 쉴 틈.
    static let overlayHeight: CGFloat = 50
    /// 바 자체의 높이. 아이콘과 짧은 라벨을 48pt 안에 둔다.
    private static let barHeight: CGFloat = 48
    let onSelect: (NavTab) -> Void
    /// 사진 위에 띄울 때는 불투명한 판을 깔지 않는다 — 전면 사진이 그만큼 잘려 보인다.
    /// 대신 아래에서 올라오는 옅은 어둠만 깔아 흰 아이콘이 어떤 장면 위에서도 읽히게 한다.
    var floating: Bool = false

    /// 기존의 낮은 바 높이는 유지한다. 아이콘과 작은 라벨로 탭의 뜻을 함께 보여 준다.
    var body: some View {
        if isVisible {
            HStack(spacing: 0) {
                ForEach(NavTab.allCases) { tab in
                    let active = activeTab == tab
                    Button {
                        onSelect(tab)
                    } label: {
                        VStack(spacing: 1) {
                            Image(systemName: Self.symbol(for: tab, active: active))
                                .font(.system(size: 20, weight: active ? .semibold : .regular))
                                .frame(height: 23)
                            Text(LocalizedStringKey(tab.title))
                                .font(.app(11, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(tint(active: active))
                        .frame(maxWidth: .infinity, minHeight: Self.barHeight, maxHeight: Self.barHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SpringPressButtonStyle(pressedScale: 0.9))
                    .accessibilityLabel(Text(LocalizedStringKey(tab.title)))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12)
            .background {
                if floating {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.5)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    // 그라데이션은 바보다 조금 위에서 시작해야 경계가 보이지 않는다.
                    .padding(.top, -28)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
                } else {
                    AppTheme.background.ignoresSafeArea(edges: .bottom)
                }
            }
            .overlay(alignment: .top) {
                if !floating {
                    Rectangle().fill(AppTheme.border).frame(height: 0.5)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func tint(active: Bool) -> Color {
        if active { return AppTheme.romancePinkAction }
        return floating ? .white.opacity(0.72) : AppTheme.secondaryText
    }

    /// 고른 탭은 채운 아이콘, 나머지는 선 아이콘. `NavTab.icon` 은 탭마다 채움 여부가
    /// 섞여 있어서 여기서 이름을 맞춘다.
    private static func symbol(for tab: NavTab, active: Bool) -> String {
        let base = tab.icon.replacingOccurrences(of: ".fill", with: "")
        return active ? base + ".fill" : base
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

            Button(expanded ? "줄이기" : LocaleStore.text("더보기")) {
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

// MARK: - Heart Burst Effect

/// Dramatic heart animation: a big center heart pops in and swooshes to the
/// top-right while a scatter of small hearts float upward. Drive it by bumping
/// `trigger` (e.g. an incrementing counter) each time a like/follow fires.
struct HeartBurstEffect: View {
    let trigger: Int

    @State private var flyers: [BurstHeart] = []
    @State private var centers: [UUID] = []

    var body: some View {
        ZStack {
            ForEach(centers, id: \.self) { id in
                CenterBurstView {
                    centers.removeAll { $0 == id }
                }
            }

            ZStack {
                ForEach(flyers) { heart in
                    BurstFlyingHeartView(heart: heart) {
                        flyers.removeAll { $0.id == heart.id }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 34)
            .padding(.bottom, 250)
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, newValue in
            guard newValue > 0 else { return }
            spawn()
        }
    }

    private func spawn() {
        centers.append(UUID())

        let count = Int.random(in: 8...11)
        flyers.append(contentsOf: (0..<count).map { i in
            BurstHeart(
                startX: CGFloat.random(in: -16...16),
                driftX: CGFloat.random(in: -170...90),
                rise: CGFloat.random(in: 340...560),
                rotation: Double.random(in: -60...60),
                size: CGFloat.random(in: 20...48),
                duration: Double.random(in: 0.9...1.5),
                delay: Double(i) * 0.05
            )
        })
    }
}

/// Big center heart that pops in and swooshes to the top-right, then removes
/// itself. Created only when a burst fires, so it never auto-plays on appear.
private struct CenterBurstView: View {
    let onFinished: () -> Void

    @State private var go = 0

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 150, weight: .bold))
            .foregroundStyle(
                LinearGradient(
                    colors: [Color(red: 1.0, green: 0.45, blue: 0.64), Color(red: 0.95, green: 0.13, blue: 0.36)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: .pink.opacity(0.6), radius: 28, y: 4)
            .keyframeAnimator(initialValue: BurstValues(), trigger: go) { content, value in
                content
                    .scaleEffect(value.scale)
                    .offset(x: value.offsetX, y: value.offsetY)
                    .opacity(value.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.25, duration: 0.20, spring: .bouncy)
                    CubicKeyframe(1.0, duration: 0.14)
                    CubicKeyframe(0.35, duration: 0.62)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1.0, duration: 0.10)
                    LinearKeyframe(1.0, duration: 0.34)
                    CubicKeyframe(0.0, duration: 0.52)
                }
                KeyframeTrack(\.offsetX) {
                    LinearKeyframe(0, duration: 0.34)
                    CubicKeyframe(220, duration: 0.62)
                }
                KeyframeTrack(\.offsetY) {
                    LinearKeyframe(0, duration: 0.34)
                    CubicKeyframe(-380, duration: 0.62)
                }
            }
            .onAppear {
                go = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
                    onFinished()
                }
            }
    }
}

private struct BurstValues {
    var scale: CGFloat = 0.2
    var offsetX: CGFloat = 0
    var offsetY: CGFloat = 0
    var opacity: Double = 0
}

private struct BurstHeart: Identifiable {
    let id = UUID()
    let startX: CGFloat
    let driftX: CGFloat
    let rise: CGFloat
    let rotation: Double
    let size: CGFloat
    let duration: Double
    let delay: Double
}

private struct BurstFlyingHeartView: View {
    let heart: BurstHeart
    let onFinished: () -> Void

    @State private var t: CGFloat = 0

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: heart.size, weight: .bold))
            .foregroundStyle(
                LinearGradient(
                    colors: [Color(red: 1.0, green: 0.42, blue: 0.62), Color(red: 0.95, green: 0.13, blue: 0.36)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: .pink.opacity(0.55), radius: 8, y: 2)
            .scaleEffect(scale)
            .rotationEffect(.degrees(heart.rotation * Double(t)))
            .offset(x: heart.startX + heart.driftX * t, y: -heart.rise * t)
            .opacity(opacity)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + heart.delay) {
                    withAnimation(.easeOut(duration: heart.duration)) {
                        t = 1
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + heart.delay + heart.duration) {
                    onFinished()
                }
            }
    }

    private var scale: CGFloat {
        0.4 + min(t * 6, 1) * 0.8
    }

    private var opacity: Double {
        Double(1 - max(0, (t - 0.55) / 0.45))
    }
}

/// 눌러서 멈췄을 때 가운데 잠깐 떴다 사라지는 표시.
///
/// 계속 띄워 두면 정작 보려던 화면을 가린다. 멈췄다는 사실은 한 번 알려 주면 되고,
/// 그다음부터는 멈춰 있는 화면 자체가 그걸 말한다. 다시 누르면 또 잠깐 뜬다.
///
/// 조건(활성 페이지인가·영상인가)은 호출부가 이미 알고 있으므로 `isPaused` 하나로
/// 합쳐 받는다. 뷰를 조건부로 만들지 않고 늘 두는 건, 사라질 때도 사라지는 게
/// 보여야 하기 때문이다 — `if` 로 걷어내면 페이드 없이 툭 끊긴다.
struct PausedIndicator: View {
    let isPaused: Bool
    var size: CGFloat = 54

    /// 이만큼 보였다가 사라진다.
    private static let visibleSeconds: Double = 0.7

    @State private var shown = false

    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white.opacity(0.9))
            .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.86)
            // 뜰 때는 빠르게, 질 때는 천천히. 눈에 띄되 거슬리지 않는다.
            .animation(.easeOut(duration: shown ? 0.12 : 0.32), value: shown)
            .allowsHitTesting(false)
            .task(id: isPaused) {
                guard isPaused else {
                    shown = false
                    return
                }
                shown = true
                try? await Task.sleep(nanoseconds: UInt64(Self.visibleSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                shown = false
            }
    }
}
