import SwiftUI

/// 단계를 고르고 통화에 들어가기 직전에 읽는 화면.
///
/// 두 장이다. 앞장은 **이번 판의 규칙**, 뒷장은 **이 챕터의 이야기**다.
/// 규칙을 앞에 두는 건, 통화 안에서 처음 알게 되면 이미 늦기 때문이다 — 열 번뿐이라는
/// 것도 중간에 고백할 수 있다는 것도 다 쓰고 나서 알면 계획할 방법이 없다.
///
/// 위쪽 단계 표시와 아래 버튼은 넘겨도 자리를 지킨다. 두 장 다 같은 도전에 대한
/// 이야기라, 넘길 때마다 제목이 바뀌면 다른 화면으로 온 것처럼 보인다.
struct CallStorylineSheet: View {
    let character: Character
    let stage: CallStage
    /// 서버가 준 이 단계의 이야기. 없으면 앱 안의 기본 문구로 떨어진다.
    var serverStory: String? = nil
    /// 서버가 준 넘겨 읽는 소개. 있으면 이걸로 열고, 규칙은 맨 뒤에 붙는다.
    var introPages: [StageIntroPage] = []
    /// 웹툰 인트로(독백+사진). 있으면 `introPages` 대신 이걸 그린다 — 서버가 채우는 순간 전환된다.
    var introPanels: [StageIntroPanel] = []
    /// 소개 장에 붙은 사진이 없을 때 깔 그림.
    var stagePhoto: URL? = nil
    /// 소개 장 뒤에 돌릴 영상. 이 단계의 대기 클립이다.
    ///
    /// 앞 화면(단계 고르기)이 이미 카드에서 틀고 있던 그 파일이라 대개 캐시에 있다 —
    /// 여기서 새로 받는 일이 없어 넘어오자마자 돈다. 없으면 사진으로 떨어진다.
    var stageVideo: URL? = nil
    let onStart: () -> Void

    @State private var page = 0
    /// 웹툰 인트로를 끝까지 읽었는지 — 시작 버튼은 이게 참이어야 열린다.
    @State private var panelsDone = false
    /// "계속" 버튼이 다음 패널을 부를 때 올리는 신호.
    @State private var panelReveal = 0

    /// 웹툰 인트로가 있는지. 있으면 넘김 장 대신 이걸 그린다.
    private var hasPanels: Bool { !introPanels.isEmpty }

    /// 서버가 소개를 내려줬는지. 내려줬으면 화면 구성이 통째로 달라진다.
    private var hasIntro: Bool { !hasPanels && !introPages.isEmpty }

    /// 마지막 장.
    ///
    /// 소개가 있으면 [소개 n장 + 규칙], 없으면 예전처럼 [규칙 + 이야기] 두 장이다.
    /// 소개를 앞에 두는 건 이야기가 먼저 걸려야 규칙이 읽히기 때문이다 — 규칙만
    /// 먼저 들이밀면 무엇에 대한 규칙인지 모른 채 넘기게 된다.
    private var lastPage: Int { hasIntro ? introPages.count : 1 }
    private var isLastPage: Bool { hasPanels ? panelsDone : page >= lastPage }

    private var story: CallStoryline {
        CallStoryline.of(stage: stage, characterName: character.name)
    }

    /// 이야기 장의 태그. 소개가 없는 구성([규칙, 이야기])에서만 쓰인다.
    private var storyPageTag: Int { 1 }

    var body: some View {
        VStack(spacing: 0) {
            // 소개 장은 사진이 화면을 채우는 연출이라 머리말을 얹지 않는다.
            if !hasIntro || isLastPage { stageHeader }

            ZStack {
                // 배경은 장을 넘겨도 갈리지 않는다. 한 벌을 계속 돌린다.
                introBackdrop

                if hasPanels {
                    // 웹툰 인트로 — 내리는 동작마다 패널이 툭툭 나타난다. 시작은 다 읽어야 열린다.
                    StageIntroPanelsView(
                        panels: introPanels,
                        finished: $panelsDone,
                        revealRequest: panelReveal
                    )
                } else {
                TabView(selection: $page) {
                    if hasIntro {
                        ForEach(Array(introPages.enumerated()), id: \.element.id) { idx, item in
                            StageIntroPageView(
                                page: item,
                                // 보이는 장에서만 타이핑이 시작된다 — 미리 만들어진 옆 장에서
                                // 연출이 먼저 돌아 버리는 걸 막는다.
                                isActive: page == idx
                            )
                            .tag(idx)
                        }
                        rulesPage.tag(introPages.count)
                    } else {
                        rulesPage.tag(0)
                        storyPage.tag(1)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .overlay(alignment: .topTrailing) { skipButton }
                }
            }

            ctaBar
        }
        .background(Color(white: 0.1))
    }

    /// 소개 장 뒤에 깔리는 것. 영상이 있으면 영상, 없으면 사진이다.
    ///
    /// 규칙 장에서는 걷는다 — 글이 빽빽한 장이라 뒤에서 사람이 움직이면 읽기 어렵다.
    /// 재생도 같이 멈춰서 안 보는 영상이 회선을 쓰지 않는다.
    @ViewBuilder
    private var introBackdrop: some View {
        if hasIntro {
            ZStack {
                if let stageVideo {
                    // 받아 둔 파일이 있으면 로컬로 튼다. 앞 화면에서 이미 틀던 그 파일이다.
                    RemoteVideoPlayerView(
                        videoURL: CallMediaCache.shared.playbackURL(for: stageVideo),
                        isPlaying: !isLastPage,
                        isMuted: true
                    )
                } else {
                    RemoteCharacterImage(character: character, url: stagePhoto)
                }

                LinearGradient(
                    colors: [
                        .black.opacity(0.5), .black.opacity(0.05),
                        .black.opacity(0.7), .black.opacity(0.96),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .opacity(isLastPage ? 0 : 1)
            .animation(.easeInOut(duration: 0.25), value: isLastPage)
            .clipped()
            .allowsHitTesting(false)
        }
    }

    /// 소개를 건너뛰고 규칙 장으로 간다.
    ///
    /// 바로 통화로 보내지는 않는다. 두 번째 도전부터는 이야기를 이미 읽었지만 규칙은
    /// 매번 확인하는 자리고, 무엇보다 시작 단추가 그 장에 있다 — 건너뛰기가 곧 시작이
    /// 되면 읽을 생각이 없던 사람도 통화에 들어가 있게 된다.
    @ViewBuilder
    private var skipButton: some View {
        if hasIntro, !isLastPage {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { page = lastPage }
            } label: {
                HStack(spacing: 4) {
                    Text("건너뛰기")
                        .font(.app(12, weight: .semibold))
                    Image(systemName: "forward.fill")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(.black.opacity(0.4), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.22), lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .padding(.top, 14)
            .padding(.trailing, 16)
            .accessibilityIdentifier("stage-intro-skip")
        }
    }

    // MARK: - 고정 머리

    /// 어느 단계의 도전인지. 넘겨도 자리를 지킨다.
    private var stageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            AppTagChip(text: stage.badge)

            Text(stage.name)
                .font(.app(28, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    // MARK: - 앞장: 규칙

    private var rulesPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                objectiveCard

                VStack(alignment: .leading, spacing: 16) {
                    rule(icon: "bubble.left.and.bubble.right.fill",
                         title: "내가 말할 수 있는 건 \(CallMission.turnLimit)번이에요",
                         detail: "내가 보내는 말만 세요. \(character.name.withParticle("이", "가")) 하는 대답은 횟수에 들어가지 않아요. \(CallMission.turnLimit)번을 다 쓰면 이번 도전은 거기서 끝나요.")

                    rule(icon: "heart.fill",
                         title: "중간에 고백할 수 있어요",
                         detail: "몇 마디 나눈 뒤부터 고백할 수 있어요. 다만 고백하면 그 자리에서 판정이 나고 통화가 끝나요 — 남은 횟수는 사라져요.")

                    rule(icon: "chart.line.uptrend.xyaxis",
                         title: "나눈 이야기로 호감도가 매겨져요",
                         detail: "통화가 끝나면 친밀 · 신뢰 · 편안 · 끌림 네 가지를 매겨서 이번 사이를 넘겼는지 정해요. 넘기면 다음 이야기가 열려요.")

                    rule(icon: "lightbulb.fill",
                         title: "무슨 얘길 할지 모르겠다면",
                         detail: "프로필에 \(character.name.withParticle("이", "가")) 좋아하는 것과 TMI가 적혀 있어요. 아무 말이나 꺼내는 것보다 그 사람이 좋아하는 이야기를 꺼내는 쪽이 훨씬 잘 통해요.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    private var objectiveCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "target")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AppTheme.romancePink)
                .frame(width: 38, height: 38)
                .background(AppTheme.romancePink.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("이번 도전의 목표")
                    .font(.app(12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Text(story.objective)
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(.white)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func rule(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.08), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.app(13))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 뒷장: 이야기

    /// 서버가 쓴 글이 있으면 그대로 읽는다. 문단만 나눠 소설처럼 앉힌다.
    private var storyPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    settingChip(icon: "mappin.and.ellipse", text: story.place)
                    settingChip(icon: "clock", text: story.time)
                }

                // 이야기도 한 글자씩 떨어진다. 문단은 앞 문단이 다 떨어진 뒤에 시작한다 —
                // 동시에 흐르면 어디를 읽어야 할지 흩어진다.
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { idx, paragraph in
                    TypedText(
                        text: paragraph,
                        perCharacter: 0.018,
                        startDelay: 0.15
                            + Double(paragraphs.prefix(idx).map(\.count).reduce(0, +)) * 0.018
                            + Double(idx) * 0.35,
                        isActive: page == storyPageTag
                    )
                    .font(.app(15))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineSpacing(7)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    /// 읽을 문단.
    ///
    /// 서버 글은 빈 줄로 문단을 나눈 그대로 쓴다. 없으면 앱 안 문구를 이어 붙여
    /// 한 덩이로 읽히게 만든다 — 예전처럼 번호를 매겨 늘어놓으면 이야기가 아니라
    /// 할 일 목록으로 읽힌다.
    private var paragraphs: [String] {
        if let raw = serverStory?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let split = raw.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return split.isEmpty ? [raw] : split
        }
        return [story.logline, story.beats.joined(separator: " ")]
            .filter { !$0.isEmpty }
    }

    private func settingChip(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.app(12, weight: .semibold))
        }
        .foregroundStyle(.white.opacity(0.7))
        .padding(.horizontal, 11)
        .frame(height: 30)
        .background(.white.opacity(0.08), in: Capsule())
    }

    // MARK: - CTA

    /// 아래 버튼은 마지막 장에 닿기 전까지 '다음 장'이다.
    ///
    /// 규칙만 보고 바로 시작해 버리면 이야기를 못 읽고 들어간다. 그렇다고 버튼을
    /// 잠가 두면 왜 안 눌리는지 모른 채 화면을 노려보게 되므로, 잠그는 대신
    /// 다음 장으로 넘긴다 — 스와이프로 넘겨도 되고 이 버튼을 눌러도 된다.
    ///
    /// 닫기 버튼은 두지 않는다. 위쪽 드래그 손잡이가 그 일을 한다.
    private var ctaBar: some View {
        Button {
            if isLastPage {
                onStart()
            } else if hasPanels {
                panelReveal += 1
            } else {
                withAnimation(.easeOut(duration: 0.25)) { page += 1 }
            }
        } label: {
            HStack(spacing: 8) {
                // 다음 장으로 넘기는 버튼일 때는 꺾쇠가 글 뒤에 온다 — 앞에 두면
                // 뒤로 가는 것처럼 읽힌다.
                if !isNextButton {
                    Image(systemName: ctaIcon)
                        .font(.system(size: 15, weight: .bold))
                }
                Text(ctaTitle)
                    .font(.app(16, weight: .bold))
                if isNextButton {
                    Image(systemName: ctaIcon)
                        .font(.system(size: 13, weight: .bold))
                        .opacity(0.85)
                }
            }
            .foregroundStyle(stage.isPlayable ? .white : .white.opacity(0.45))
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                if stage.isPlayable {
                    Capsule().fill(AppTheme.romancePink)
                } else {
                    Capsule().fill(.white.opacity(0.08))
                        .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
                }
            }
        }
        .buttonStyle(SpringPressButtonStyle())
        .disabled(!stage.isPlayable)
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Color(white: 0.1))
    }

    private var ctaTitle: String {
        if stage.isCleared { return "클리어한 이야기예요" }
        guard stage.isUnlocked else {
            guard let previous = stage.previousName else { return "아직 잠긴 단계예요" }
            return "'\(previous)'를 넘겨야 열려요"
        }
        if hasIntro || hasPanels { return isLastPage ? "도전 시작하기" : "계속" }
        return isLastPage ? "도전 시작하기" : "어떤 이야기인지 보기"
    }

    /// 지금 이 버튼이 '다음 장'인가.
    private var isNextButton: Bool { stage.isPlayable && !isLastPage }

    private var ctaIcon: String {
        guard stage.isPlayable else { return "lock.fill" }
        return isLastPage ? "video.fill" : "chevron.right"
    }
}
