import SwiftUI

/// 통화 성공 뒤 단계 선택 화면에서 딱 한 번 재생할 완료/해금 연결 정보.
struct StageUnlockTransition: Equatable {
    let completedStageIndex: Int
    let unlockedStageIndex: Int
}

// MARK: - Success transition effects

/// 방금 끝낸 카드에서 먼저 터지는 CLEAR 도장.
private struct StageClearCelebration: View {
    let stageIndex: Int

    @State private var active = false
    @State private var particlesFaded = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [AppTheme.romancePink.opacity(0.38), .black.opacity(0.12), .clear], center: .center, startRadius: 20, endRadius: 340)
                .allowsHitTesting(false)
            Circle()
                .stroke(.white.opacity(0.88), lineWidth: 2)
                .frame(width: 280, height: 280)
                .scaleEffect(active ? 1.45 : 0.2)
                .opacity(active ? 0 : 1)

            Circle()
                .stroke(AppTheme.romancePink.opacity(0.9), lineWidth: 3)
                .frame(width: 220, height: 220)
                .scaleEffect(active ? 1.38 : 0.25)
                .opacity(active ? 0 : 1)

            StageBurstParticles(expanded: active, faded: particlesFaded)

            VStack(spacing: 3) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(.white.opacity(0.82))

                Image(systemName: "checkmark")
                    .font(.system(size: 32, weight: .black))
                    .foregroundStyle(AppTheme.romancePink)
                    .frame(width: 52, height: 52)
                    .background(.white, in: Circle())

                Text("STAGE \(stageIndex)")
                    .font(.app(14, weight: .black))
                    .tracking(1.6)

                Text("CLEAR!")
                    .font(.app(40, weight: .black))
            }
            .foregroundStyle(.white)
            .frame(width: 224, height: 224)
            .background(
                LinearGradient(
                    colors: [Color(red: 1, green: 0.42, blue: 0.67), AppTheme.romancePink, Color(red: 0.78, green: 0.12, blue: 0.37)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: Circle()
            )
            .overlay { Circle().stroke(.white.opacity(0.82), lineWidth: 2) }
            .overlay { Circle().stroke(.white.opacity(0.28), lineWidth: 7).padding(7) }
            .shadow(color: AppTheme.romancePink.opacity(0.72), radius: 30, y: 8)
            .scaleEffect(active ? 1 : 0.3)
            .rotationEffect(.degrees(active ? 0 : -12))
            .opacity(active ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.44, dampingFraction: 0.6)) {
                active = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1000))
                withAnimation(.easeOut(duration: 0.3)) { particlesFaded = true }
            }
        }
        .sensoryFeedback(.success, trigger: active)
    }
}

/// 다음 카드에 도착한 뒤 별도로 터지는 UNLOCK 연출.
private struct StageUnlockCelebration: View {
    let stageIndex: Int

    @State private var active = false
    @State private var particlesFaded = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [AppTheme.romancePink.opacity(0.38), .black.opacity(0.12), .clear], center: .center, startRadius: 20, endRadius: 340)
                .allowsHitTesting(false)
            Circle()
                .fill(.white.opacity(active ? 0 : 0.9))
                .frame(width: 90, height: 90)
                .scaleEffect(active ? 4.2 : 0.2)
                .opacity(active ? 0 : 1)

            Circle()
                .stroke(AppTheme.romancePink, lineWidth: 4)
                .frame(width: 130, height: 130)
                .scaleEffect(active ? 2.8 : 0.2)
                .opacity(active ? 0 : 1)

            StageBurstParticles(expanded: active, faded: particlesFaded)

            VStack(spacing: 5) {
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 48, weight: .black))
                    .symbolEffect(.bounce, value: active)

                Text("STAGE \(stageIndex)")
                    .font(.app(14, weight: .black))
                    .tracking(1.6)

                Text("UNLOCK")
                    .font(.app(36, weight: .black))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .frame(width: 240, height: 190)
            .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(AppTheme.romancePink.opacity(0.95), lineWidth: 2)
            }
            .shadow(color: AppTheme.romancePink.opacity(0.72), radius: 30)
            .scaleEffect(active ? 1 : 0.45)
            .opacity(active ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.46, dampingFraction: 0.58)) {
                active = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1000))
                withAnimation(.easeOut(duration: 0.28)) { particlesFaded = true }
            }
        }
        .sensoryFeedback(.success, trigger: active)
    }
}

private struct StageBurstParticles: View {
    let expanded: Bool
    let faded: Bool

    var body: some View {
        ZStack {
            ForEach(0..<24, id: \.self) { index in
                let angle = Double(index) / 24 * Double.pi * 2
                let radius = CGFloat(155 + (index % 3) * 20)
                let x = expanded ? CGFloat(cos(angle)) * radius : 0
                let y = expanded ? CGFloat(sin(angle)) * radius : 0

                Capsule()
                    .fill(particleColor(index))
                    .frame(width: index.isMultiple(of: 2) ? 7 : 5,
                           height: index.isMultiple(of: 3) ? 16 : 9)
                    .offset(x: x, y: y)
                    .rotationEffect(.degrees(expanded ? Double(index * 47) : 0))
                    .opacity(expanded && !faded ? 1 : 0)
                    .scaleEffect(expanded ? 1 : 0.2)
                    .animation(
                        .easeOut(duration: 0.72).delay(Double(index % 4) * 0.025),
                        value: expanded
                    )
            }
        }
    }

    private func particleColor(_ index: Int) -> Color {
        switch index % 3 {
        case 0: .white
        case 1: AppTheme.romancePink
        default: Color(red: 1, green: 0.83, blue: 0.3)
        }
    }
}

/// 웹 콘셉트 3의 '잠긴 문이 양옆으로 열리는' 모션을 실제 단계 전환에 사용한다.
/// 클리어 때도 같은 문법을 쓰되, 완료 체크를 남겨 두어 한 흐름처럼 느껴지게 한다.
private struct StageDoorCelebration: View {
    enum Mode: Equatable { case clear, unlock }

    let stageIndex: Int
    let mode: Mode

    @State private var glow = false
    @State private var open = false
    @State private var copyVisible = false

    private var isUnlock: Bool { mode == .unlock }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let radius = min(width * 0.09, 28)

            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(AppTheme.romancePink.opacity(glow ? 0.34 : 0.10))
                    .blur(radius: glow ? 25 : 10)
                    .padding(-8)

                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.16, green: 0.05, blue: 0.15), Color.black.opacity(0.92)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                StageBurstParticles(expanded: open, faded: copyVisible)

                VStack(spacing: 7) {
                    Image(systemName: isUnlock ? "lock.open.fill" : "checkmark")
                        .font(.system(size: min(width * 0.09, 27), weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: min(width * 0.18, 58), height: min(width * 0.18, 58))
                        .background(AppTheme.romancePink, in: Circle())
                        .shadow(color: AppTheme.romancePink.opacity(0.65), radius: glow ? 24 : 8)
                        .scaleEffect(open ? 0.78 : 1)
                        .opacity(open ? 0 : 1)

                    Text("STAGE \(stageIndex)")
                        .font(.app(11, weight: .black))
                        .tracking(1.7)
                        .foregroundStyle(AppTheme.romancePink)
                    Text(isUnlock ? "UNLOCKED" : "CLEAR!")
                        .font(.app(min(width * 0.075, 25), weight: .black))
                        .foregroundStyle(.white)
                }
                .opacity(copyVisible ? 1 : 0)
                .scaleEffect(copyVisible ? 1 : 0.9)

                HStack(spacing: 2) {
                    doorPanel(side: -1)
                    doorPanel(side: 1)
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))

                Image(systemName: isUnlock ? "lock.fill" : "checkmark.circle.fill")
                    .font(.system(size: min(width * 0.085, 25), weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: min(width * 0.18, 62), height: min(width * 0.18, 62))
                    .background(AppTheme.romancePink, in: Circle())
                    .shadow(color: AppTheme.romancePink.opacity(0.7), radius: glow ? 24 : 8)
                    .scaleEffect(open ? 0.7 : 1)
                    .opacity(open ? 0 : 1)
            }
            .frame(width: width, height: height)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.58).repeatCount(2, autoreverses: true)) {
                glow = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) { open = true }
                try? await Task.sleep(for: .milliseconds(230))
                withAnimation(.easeOut(duration: 0.36)) { copyVisible = true }
            }
        }
        .sensoryFeedback(.success, trigger: open)
    }

    private func doorPanel(side: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 27, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay { Rectangle().fill(.white.opacity(0.15)).frame(width: 1) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(x: open ? side * (isUnlock ? 160 : 92) : 0)
    }
}

private enum StageUnlockAnimationPhase: Equatable {
    case idle
    case preparing
    case clearing
    case sliding
    case unlocking
    case revealed
}

/// 통화를 걸기 전에 '어느 단계의 그녀를 만날지' 고르는 화면. 관계 단계와 무관하게 항상 거친다.
///
/// 단계마다 의상·장소가 통째로 다른 클립 세트가 한 벌씩 있다(ADR-0015).
/// 그래서 고르는 행위 자체가 미리보기여야 한다 — 목록을 훑고 따로 '클립 보기'를 누르는 대신,
/// 가운데 온 카드가 그 단계의 클립을 바로 튼다.
///
/// 양옆으로 이웃 단계를 걸쳐 두는 건 잠긴 단계를 감추지 않기 위해서다.
/// 다음 단계가 눈에 걸쳐 있어야 '저기까지 가면 저런 게 나온다'가 보인다.
struct CallStagePickerView: View {
    let character: Character
    let unlockTransition: StageUnlockTransition?
    let onUnlockAnimationFinished: () -> Void
    let startRequestPending: Bool
    let onStoryVisibilityChanged: (Bool) -> Void
    let onBack: () -> Void
    /// 고른 단계로 건다. 프로필의 `call_locales` 를 같이 넘긴다 — 지금 언어로 걸 수 없으면
    /// 연결 화면을 열기 전에 받는 쪽이 언어 안내를 띄운다.
    let onStart: (CallStage, _ callLocales: [String]?) -> Void

    @State private var catalog: CallStageCatalog?
    /// 이 캐릭터와 통화할 수 있는 언어(프로필 `call_locales`). nil 이면 언어로 막지 않는다.
    @State private var callLocales: [String]?
    @State private var loadFailed = false
    @State private var reloadID = 0

    private var stages: [CallStage] { catalog?.stages ?? [] }

    /// ScrollView 가 알려 주는 현재 위치. 스크롤 도중이나 첫 배치 직후에는 nil 이 들어온다.
    @State private var scrollID: Int?
    /// 실제로 가운데 있다고 보는 카드. scrollID 의 nil 은 무시하고 마지막 값을 지킨다.
    ///
    /// 이 둘을 나눈 이유가 있다. 하나로 쓰면 화면에 들어온 직후 바인딩이 nil 로 덮어써서
    /// 어느 카드도 재생 대상이 되지 못한다 — 스테이지를 한 번 넘겼다 돌아와야 영상이
    /// 나오던 게 그것이다.
    @State private var centeredID: Int?
    /// 첫 배치에서 가운데 카드를 제자리에 놓았는가. 놓기 전에는 캐러셀을 숨긴다.
    ///
    /// `scrollPosition` 의 초기값이 첫 배치에 안 먹으면 1단계 카드가 한 프레임 보였다가
    /// 아래 `scrollTo` 로 지금 단계로 튄다. 그 한 프레임이 "다른 단계가 번쩍였다"로 보였다.
    @State private var carouselPlaced = false
    /// 단계별 대표 클립. 세트가 아직 없는 단계는 비어 있고 포스터 사진으로 떨어진다.
    @State private var clipURLs: [Int: URL] = [:]
    @State private var posterURL: URL?
    /// 서버가 쓴 단계별 이야기. 프로필 상세와 같은 응답에서 온다.
    @State private var stageStories: [Int: String] = [:]
    /// 단계마다 넘겨 읽는 소개. 서버가 안 주면 비고, 시트는 예전 화면으로 돈다.
    @State private var stageIntros: [Int: [StageIntroPage]] = [:]
    @State private var stagePanels: [Int: [StageIntroPanel]] = [:]
    /// 단계별 사진. 도전 단계를 뺀 나머지 카드가 쓴다.
    @State private var photoURLs: [Int: URL] = [:]
    /// 캐시에 파일이 떨어질 때마다 올려 로컬 URL 로 다시 그리게 하는 트리거.
    /// 이야기를 펼쳐 놓은 카드. 카드를 눌러야만 열린다.
    @State private var storyStage: CallStage?
    /// 성공 직후에는 완료 카드와 새 카드를 순서대로 보여 준다.
    @State private var unlockPhase: StageUnlockAnimationPhase = .idle
    @State private var didPlayUnlockTransition = false
    /// 나갔다 돌아올 수 있는 열린 판. 그 단계 버튼이 "이어서 하기"가 된다(웹과 같다).
    @State private var resumable: ResumableCall?
    /// "처음부터 다시"는 진행을 버린다 — 한 번 누르면 확인 문구로 바뀌고 다시 눌러야 판을 닫는다.
    /// 확인은 누른 그 카드에만 유효하다 — 다른 카드로 넘기면 저절로 풀린다.
    @State private var restartConfirmStage: Int?
    @State private var restartClosing = false

    /// 이어서 할 수 있는 열린 판. `stage` 는 그 통화가 도전 중인 단계(mission_stage).
    private struct ResumableCall: Equatable {
        let callID: Int
        let stage: Int?
        let turnsRemaining: Int?
    }

    /// 양옆 카드가 걸쳐 보이는 폭.
    private static let peek: CGFloat = 26
    private static let spacing: CGFloat = 12
    /// 프로필 플립 카드와 같은 비율(345:560) — 같은 '카드'로 읽히게 맞췄다.
    private static let cardRatio: CGFloat = 345.0 / 560.0
    private static let cornerRadius: CGFloat = 26

    init(
        character: Character,
        unlockTransition: StageUnlockTransition? = nil,
        onUnlockAnimationFinished: @escaping () -> Void = {},
        startRequestPending: Bool = false,
        onStoryVisibilityChanged: @escaping (Bool) -> Void = { _ in },
        onBack: @escaping () -> Void,
        onStart: @escaping (CallStage, _ callLocales: [String]?) -> Void
    ) {
        self.character = character
        self.unlockTransition = unlockTransition
        self.onUnlockAnimationFinished = onUnlockAnimationFinished
        self.startRequestPending = startRequestPending
        self.onStoryVisibilityChanged = onStoryVisibilityChanged
        self.onBack = onBack
        self.onStart = onStart
    }

    private var selected: CallStage? {
        stages.first { $0.id == centeredID }
    }

    var body: some View {
        ZStack {
            Group {
                if catalog != nil {
                    loadedContent
                } else if loadFailed {
                    failureContent
                } else if unlockTransition != nil {
                    transitionLoadingContent
                } else {
                    loadingContent
                }
            }
            .opacity(storyStage == nil ? 1 : 0)
            .allowsHitTesting(storyStage == nil)
            .accessibilityHidden(storyStage != nil)

            if let stage = storyStage {
                CallStorylineSheet(
                    character: character,
                    stage: stage,
                    serverStory: stageStories[stage.index],
                    introPages: stageIntros[stage.index] ?? [],
                    introPanels: stagePanels[stage.index] ?? [],
                    stagePhoto: photoURLs[stage.index] ?? posterURL,
                    stageVideo: clipURLs[stage.index],
                    profilePhoto: posterURL,
                    startRequestPending: startRequestPending,
                    onClose: { storyStage = nil },
                    // 연결 화면이 준비될 때까지 이야기를 유지한다. 먼저 닫으면
                    // 마이크 확인을 기다리는 동안 단계 선택 화면이 드러난다.
                    onStart: { onStart(stage, callLocales) }
                )
                .preferredColorScheme(.dark)
                .zIndex(1)
            }
        }
        .background(AppTheme.background)
        .task(id: "\(character.id)-\(reloadID)") {
            await loadCatalog()
            await playUnlockTransitionIfNeeded()
        }
        .task(id: "resume-\(character.id)-\(reloadID)") {
            await loadResumable()
        }
        .onDisappear {
            onStoryVisibilityChanged(false)
            if unlockTransition != nil { onUnlockAnimationFinished() }
        }
        .onChange(of: storyStage) { _, stage in
            onStoryVisibilityChanged(stage != nil)
            if let stage, let url = clipURLs[stage.index] { CallMediaCache.shared.prefetch([url]) }
        }
    }

    private var loadedContent: some View {
        VStack(spacing: 0) {
            header
            carousel
            pageDots
            ctaBar
        }
        .onAppear {
            guard let target = centeredID else { return }
            DispatchQueue.main.async {
                scrollID = target
            }
        }
    }

    private var loadingContent: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("스테이지를 불러오는 중이에요")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 성공 결과에서 돌아오는 짧은 구간은 일반 로딩 화면을 쓰지 않는다.
    /// 같은 헤더/카드 비율을 먼저 잡아 두고 실제 카드가 준비되면 그 자리에 교체해서,
    /// 흰 화면과 중앙 스피너가 갑자기 튀는 인상을 없앤다.
    private var transitionLoadingContent: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width - 52, 240)
            let height = min(proxy.size.height * 0.68, width / Self.cardRatio)

            VStack(spacing: 0) {
                header

                Spacer(minLength: 8)

                ZStack {
                    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AppTheme.romancePinkSoft,
                                    AppTheme.surface,
                                    AppTheme.romancePinkSoft.opacity(0.5)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                                .stroke(AppTheme.romancePink.opacity(0.22), lineWidth: 1)
                        }
                        .shadow(color: AppTheme.romancePink.opacity(0.12), radius: 24, y: 10)

                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(AppTheme.romancePink)
                            .scaleEffect(1.15)

                        Text("다음 이야기를 준비하고 있어요")
                            .font(.app(14, weight: .semibold))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                }
                .frame(width: width, height: height)
                .transition(.opacity)

                Spacer(minLength: 8)

                Capsule()
                    .fill(AppTheme.romancePinkSoft)
                    .frame(width: 86, height: 5)
                    .overlay {
                        Capsule()
                            .fill(AppTheme.romancePink.opacity(0.42))
                            .frame(width: 34, height: 5)
                    }

                Spacer(minLength: 18)

                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(AppTheme.romancePink.opacity(0.12))
                    .frame(height: 54)
                    .padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var failureContent: some View {
        VStack(spacing: 16) {
            Text("스테이지를 불러오지 못했어요")
                .font(.app(18, weight: .bold))
            Button("다시 시도") {
                reloadID += 1
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 위쪽은 뒤로가기만 남긴다.
    ///
    /// 제목과 설명이 있었는데, 카드가 이미 단계 이름과 밑줄로 무엇을 고르는지
    /// 말하고 있었다. 같은 말을 위에서 한 번 더 하느라 카드가 그만큼 밀려
    /// 내려갔다.
    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: - Carousel

    private var carousel: some View {
        GeometryReader { geo in
            let side = Self.peek + Self.spacing
            let cardWidth = max(geo.size.width - side * 2, 200)
            let cardHeight = min(geo.size.height, cardWidth / Self.cardRatio)

            ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Self.spacing) {
                    ForEach(stages) { stage in
                        card(stage, width: cardWidth, height: cardHeight)
                            // 가운데를 벗어난 카드는 물러나 있게 해 초점을 하나로 묶는다.
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                    .opacity(phase.isIdentity ? 1 : 0.55)
                            }
                            .id(stage.id)
                    }
                }
                .scrollTargetLayout()
                .frame(height: geo.size.height)
            }
            .contentMargins(.horizontal, side, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $scrollID, anchor: .center)
            // 자동 CLEAR → 해금 연출 중 손가락이 캐러셀 위치를 바꾸면 두 카드의
            // 인과가 끊긴다. 공개가 끝난 뒤부터 평소처럼 넘길 수 있다.
            .scrollDisabled(unlockTransition != nil && unlockPhase != .revealed)
            // nil 은 "아직 모르겠다"는 뜻이지 "선택 없음"이 아니다. 마지막 값을 지킨다.
            .onChange(of: scrollID) { _, new in
                guard let new else { return }
                centeredID = new
            }
            // scrollPosition 의 초기값만으로는 첫 배치에서 그 자리로 가지 않을 때가 있다.
            // 그러면 화면에는 1단계가 보이는데 재생 대상은 지금 단계로 잡혀서, 보이는
            // 카드가 멈춰 있고 손대야 재생되는 것처럼 보인다. 명시적으로 옮긴다.
            .onAppear {
                guard let target = centeredID else {
                    carouselPlaced = true
                    return
                }
                DispatchQueue.main.async {
                    proxy.scrollTo(target, anchor: .center)
                    scrollID = target
                    // 옮긴 위치가 한 번 그려진 다음 패스에서 보인다. 같은 패스에서 켜면
                    // 옮기기 전 배치가 그대로 한 프레임 나올 수 있다.
                    DispatchQueue.main.async { carouselPlaced = true }
                }
            }
            // 제자리에 놓기 전에는 보이지 않게 둔다. 레이아웃·스크롤은 그대로 돈다.
            .opacity(carouselPlaced ? 1 : 0)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func card(_ stage: CallStage, width: CGFloat, height: CGFloat) -> some View {
        let isCentered = stage.id == centeredID
        let isCompletedTransitionStage = stage.index == unlockTransition?.completedStageIndex
        let isUnlockedTransitionStage = stage.index == unlockTransition?.unlockedStageIndex
        let stagesUnlocking = unlockTransition != nil && unlockPhase != .revealed
        let visuallyLocked = isUnlockedTransitionStage && stagesUnlocking

        return ZStack(alignment: .topLeading) {
            clipLayer(stage)
                .frame(width: width, height: height)
                .clipped()
                .scaleEffect(visuallyLocked ? 0.95 : 1)
                .animation(.spring(response: 0.55, dampingFraction: 0.82), value: visuallyLocked)

            LinearGradient(
                colors: [.black.opacity(0.45), .clear, .clear, .black.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )

            // 잠긴 단계도 클립은 튼다. 무엇을 향해 올라가는지 보여야 오르고 싶어진다.
            // 이미 깬 단계도 같은 이유로 튼다 — 지나온 자리를 보여 주는 것이다.
            if !stage.isPlayable || visuallyLocked {
                Color.black.opacity(0.4)
                    .transition(.opacity)
            }

            // 못 고르는 카드는 한가운데에 이유를 찍는다. 구석의 작은 표시로는
            // 왜 못 고르는지가 카드를 훑는 눈에 안 걸린다. 깬 것과 잠긴 것 모두
            // 같은 자리에 같은 모양으로 둔다 — 눈이 한 군데만 보면 된다.
            if visuallyLocked, unlockPhase != .unlocking {
                stageStamp(
                    StageStamp(
                        icon: "lock.fill",
                        title: LocaleStore.text("잠김"),
                        detail: LocaleStore.text("곧 새로운 이야기가 열려요"),
                        tint: .black.opacity(0.55)
                    ),
                    width: width,
                    height: height
                )
            } else if !isRevealedByTransition(stage),
                      let stamp = stamp(for: stage),
                      !(isCompletedTransitionStage && (unlockPhase == .preparing || unlockPhase == .clearing)) {
                stageStamp(stamp, width: width, height: height)
            }

            if isCompletedTransitionStage, unlockPhase == .clearing {
                StageClearCelebration(stageIndex: stage.index)
                    .frame(width: width, height: height)
                    .transition(.opacity)
            }

            if isUnlockedTransitionStage, unlockPhase == .unlocking {
                StageUnlockCelebration(stageIndex: stage.index)
                    .frame(width: width, height: height)
                    .transition(.opacity)
            }

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    if !isGirlfriend {
                        AppTagChip(text: stage.badge, height: 26)
                    }

                    Spacer()

                }

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 5) {
                    Text(isGirlfriend
                         ? CallStoryline.of(stage: stage, characterName: character.name).place
                         : stage.name)
                        .font(.app(26, weight: .bold))
                        .foregroundStyle(.white)

                    if let caption = caption(stage) {
                        Text(caption)
                            .font(.app(12))
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    // 눌러야 나오는 걸 누를 수 있다고 알려주는 유일한 표시라, 가운데 카드에는 늘 붙여 둔다.
                    // 깬 단계에는 붙이지 않는다 — 눌러도 열리지 않는다(opensStory).
                    if isCentered && !visuallyLocked && opensStory(stage) {
                        HStack(spacing: 5) {
                            Image(systemName: "text.book.closed.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("어떤 이야기인지 보기")
                                .font(.app(12, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(.white.opacity(0.18), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.35), lineWidth: 1) }
                        .padding(.top, 7)
                    }
                }
            }
            .padding(18)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .stroke(
                    isCentered && (stage.isPlayable || isUnlockedTransitionStage)
                        ? AppTheme.romancePink
                        : .white.opacity(0.25),
                    lineWidth: isCentered ? 2 : 1
                )
                .shadow(
                    color: isUnlockedTransitionStage && (unlockPhase == .unlocking || unlockPhase == .revealed)
                        ? AppTheme.romancePink.opacity(0.7)
                        : .clear,
                    radius: unlockPhase == .unlocking ? 28 : 14
                )
        }
        .shadow(color: .black.opacity(isCentered ? 0.4 : 0.15), radius: isCentered ? 24 : 10, y: 12)
        .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        // 옆 카드를 눌렀을 땐 이야기부터 펼치지 않는다. 걸쳐 보이던 걸 끌어오는 게 먼저다.
        .onTapGesture {
            guard !stagesUnlocking else { return }
            if isCentered {
                guard opensStory(stage) else { return }
                storyStage = stage
            } else {
                // scrollID 를 움직여야 스크롤이 따라온다. centeredID 는 onChange 가 맞춘다.
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    scrollID = stage.id
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: isCentered)
        .animation(.easeOut(duration: 0.28), value: unlockPhase)
    }

    /// 카드는 늘 그 단계 사진이다 — 영상은 틀지 않는다(2026-10-06 결정).
    /// 단계 영상은 이야기 표지(photo_chat)에서만 돈다. 그 단계 사진이 없으면 프로필 사진으로 떨어진다.
    private func clipLayer(_ stage: CallStage) -> some View {
        RemoteCharacterImage(character: character, url: photoURLs[stage.index] ?? posterURL)
    }

    /// 카드 한가운데 도장. 고를 수 있는 단계에는 찍지 않는다.
    private struct StageStamp {
        let icon: String
        let title: String
        let detail: String
        let tint: Color
    }

    private func stageStamp(_ stamp: StageStamp, width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 9) {
            Image(systemName: stamp.icon)
                .font(.system(size: 24, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(stamp.tint, in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.4), lineWidth: 2) }

            Text(stamp.title)
                .font(.app(17, weight: .black))
                .foregroundStyle(.white)

            Text(stamp.detail)
                .font(.app(12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18)
        }
        .shadow(color: .black.opacity(0.5), radius: 8, y: 2)
        .frame(width: width, height: height)
    }

    private func stamp(for stage: CallStage) -> StageStamp? {
        if stage.isCleared {
            return StageStamp(
                icon: "checkmark",
                title: LocaleStore.text("클리어"),
                detail: LocaleStore.text("이미 넘긴 이야기예요"),
                tint: AppTheme.romancePink
            )
        }
        guard !stage.isUnlocked else { return nil }
        guard let previous = stage.previousName else {
            return StageStamp(
                icon: "lock.fill",
                title: LocaleStore.text("잠김"),
                detail: LocaleStore.text("아직 열리지 않은 이야기예요"),
                tint: .black.opacity(0.55)
            )
        }
        return StageStamp(
            icon: "lock.fill",
            title: LocaleStore.text("잠김"),
            detail: previousStageText("'{n}'를 먼저 넘겨야 열려요", previous: previous),
            tint: .black.opacity(0.55)
        )
    }

    /// 카드 아래 한 줄. 왜 못 고르는지는 설명이 필요하지만, 고를 수 있다는 건
    /// 아래 버튼이 이미 말하고 있어서 되풀이하지 않는다.
    private func caption(_ stage: CallStage) -> String? {
        guard isEffectivelyPlayable(stage) else { return nil }
        return isGirlfriend ? LocaleStore.text("{name}와 추억이 있는 곳이에요").replacingOccurrences(of: "{name}", with: character.name) : nil
    }

    private var pageDots: some View {
        HStack(spacing: 6) {
            ForEach(stages) { stage in
                Capsule()
                    .fill(dotStyle(stage))
                    .frame(width: stage.id == centeredID ? 20 : 6, height: 6)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: centeredID)
        .padding(.top, 16)
    }

    private func dotStyle(_ stage: CallStage) -> Color {
        if stage.id == centeredID {
            return isEffectivelyPlayable(stage) ? AppTheme.romancePink : AppTheme.secondaryText
        }
        return AppTheme.border
    }

    // MARK: - CTA

    private var ctaBar: some View {
        VStack(spacing: 0) {
            ctaButton
            if let stage = selected, resumes(stage), !isGirlfriend {
                restartButton(stage)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(AppTheme.background)
    }

    /// 이어하기 판이 있을 때만: 진행을 버리고 이 단계를 새로 시작한다. 주 버튼보다 덜 띄게.
    private func restartButton(_ stage: CallStage) -> some View {
        let confirming = restartConfirmStage == stage.index
        return Button {
            Task { await restart(stage) }
        } label: {
            Text(confirming
                 ? LocaleStore.text("지금까지의 호감도와 대화가 사라져요 · 다시 눌러 시작")
                 : LocaleStore.text("처음부터 다시"))
                .font(.app(14, weight: .semibold))
                .foregroundStyle(confirming ? AppTheme.romancePink : AppTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(restartClosing || (unlockTransition != nil && unlockPhase != .revealed))
        .opacity(restartClosing ? 0.5 : 1)
        .padding(.top, 4)
    }

    private var ctaButton: some View {
        let stage = selected
        let transitionBlocksInput = unlockTransition != nil && unlockPhase != .revealed
        let playable = stage.map(isEffectivelyPlayable) == true && !transitionBlocksInput

        // 바로 걸지 않고 이야기부터 편다.
        //
        // 무엇을 해야 하는 판인지(목표)와 몇 번 만에 해야 하는지(턴)를 통화 안에서
        // 처음 보면 이미 늦다. 들어가기 전에 한 번 읽고 들어가야 계획을 세울 수
        // 있다 — 시트의 통화 버튼이 실제로 거는 자리다.
        return Button {
            guard let stage, isEffectivelyPlayable(stage), !transitionBlocksInput else { return }
            // 여자친구는 도전이 아니라 그냥 만나는 거라 이야기를 다시 펴지 않는다.
            // 이어서 하는 판도 이미 읽은 이야기라 바로 건다.
            if isGirlfriend || resumes(stage) { onStart(stage, callLocales) } else { storyStage = stage }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: ctaIcon(stage))
                    .font(.system(size: 15, weight: .bold))
                Text(ctaTitle(stage))
                    .font(.app(16, weight: .bold))
            }
            .foregroundStyle(playable ? .white : AppTheme.secondaryText)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                if playable {
                    Capsule().fill(AppTheme.romancePink)
                } else {
                    Capsule().fill(AppTheme.mutedFill)
                        .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
                }
            }
            .shadow(
                color: playable ? AppTheme.romancePink.opacity(0.35) : .clear,
                radius: 12,
                y: 5
            )
        }
        .buttonStyle(SpringPressButtonStyle())
        .disabled(!playable)
        .animation(.easeOut(duration: 0.2), value: playable)
    }

    private func ctaTitle(_ stage: CallStage?) -> String {
        guard let stage else { return LocaleStore.text("통화하기") }
        if unlockTransition != nil && unlockPhase != .revealed {
            switch unlockPhase {
            case .idle, .preparing, .clearing:
                return LocaleStore.text("스테이지를 클리어했어요")
            case .sliding, .unlocking:
                return LocaleStore.text("새 스테이지를 여는 중이에요")
            case .revealed:
                break
            }
        }
        // 깬 단계는 다시 고를 수 없다. 왜 못 누르는지를 버튼이 직접 말한다.
        if stage.isCleared { return LocaleStore.text("클리어한 이야기예요") }
        guard isEffectivelyUnlocked(stage) else {
            guard let previous = stage.previousName else { return LocaleStore.text("아직 잠긴 단계예요") }
            return previousStageText("'{n}'를 넘겨야 열려요", previous: previous)
        }
        if !isGirlfriend, resumes(stage) {
            guard let left = resumable?.turnsRemaining else { return LocaleStore.text("이어서 하기") }
            return LocaleStore.text("이어서 하기 · {n}턴 남음").replacingOccurrences(of: "{n}", with: "\(left)")
        }
        return isGirlfriend ? LocaleStore.text("여기서 만나기") : LocaleStore.text("스테이지 도전하기")
    }

    private func previousStageText(_ key: String, previous: String) -> String {
        var text = LocaleStore.text(key).replacingOccurrences(of: "{n}", with: previous)
        if let last = previous.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.last,
           (0xAC00...0xD7A3).contains(last.value), (last.value - 0xAC00) % 28 != 0 {
            text = text.replacingOccurrences(of: "'를", with: "'을")
        }
        return text
    }

    /// 이 카드가 열린 판의 단계인가. 서버가 단계를 안 실었으면 지금 도전할 첫 단계로 본다.
    private func resumes(_ stage: CallStage) -> Bool {
        guard let resumable, isEffectivelyPlayable(stage) else { return false }
        if let open = resumable.stage { return open == stage.index }
        return stage.index == stages.first(where: isEffectivelyPlayable)?.index
    }

    /// 나갔다 돌아온 판이 있는가. 여자친구 자유 통화는 이어하기 대상이 아니다.
    /// 확인 못 하면 평소대로 — 통화 화면에 들어가면 서버가 어차피 같은 판을 돌려준다.
    private func loadResumable() async {
        resumable = nil
        guard !isGirlfriend, let cid = Int(character.id) else { return }
        guard let rows = try? await ConversationAPI.list(),
              let active = rows.first(where: { $0.characterId == cid })?.activeCall,
              let detail = try? await CallSessionAPI.detail(callID: active.callID),
              CallSessionAPI.isResumable(detail.session) else { return }
        resumable = ResumableCall(
            callID: active.callID,
            stage: detail.missionStage ?? active.missionStage,
            turnsRemaining: detail.session?.turnsRemaining
        )
    }

    /// 첫 탭은 확인 문구로 바꾸기만 한다. 두 번째 탭에 판을 닫고, 닫힌 걸 확인한 뒤에야
    /// 이야기를 연다 — 닫히기 전에 걸면 서버가 같은 판을 돌려줘 또 이어진다.
    private func restart(_ stage: CallStage) async {
        guard let open = resumable, !restartClosing else { return }
        guard restartConfirmStage == stage.index else {
            restartConfirmStage = stage.index
            return
        }
        restartClosing = true
        let closed = await CallSessionAPI.abandon(callID: open.callID)
        restartClosing = false
        restartConfirmStage = nil
        guard closed else { return }
        resumable = nil
        storyStage = stage
    }

    private func ctaIcon(_ stage: CallStage?) -> String {
        guard let stage else { return "video.fill" }
        if stage.isCleared { return "checkmark.circle.fill" }
        guard isEffectivelyUnlocked(stage) else { return "lock.fill" }
        // 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 도전이다. 카메라는
        // 무슨 일이 벌어지는지만 말하고 왜 거는지는 말하지 않는다. 탐색 화면의
        // '여자친구 만들기'와 같은 하트를 써서 둘이 같은 일이라는 걸 잇는다.
        return isGirlfriend ? "video.fill" : "heart.fill"
    }

    /// 여자친구 카드 밑줄 — 함께 갔던 곳이라는 뉘앙스.

    /// 성공 연출이 새 카드를 열어 보인 순간에는 서버 카탈로그 갱신이 한 박자 늦어도
    /// 다시 잠긴 카드로 튀지 않게 한다. 실제 상태가 도착하면 같은 결과로 자연스럽게 이어진다.
    private func isRevealedByTransition(_ stage: CallStage) -> Bool {
        stage.index == unlockTransition?.unlockedStageIndex && unlockPhase == .revealed
    }

    private func isEffectivelyUnlocked(_ stage: CallStage) -> Bool {
        stage.isUnlocked || isRevealedByTransition(stage)
    }

    private func isEffectivelyPlayable(_ stage: CallStage) -> Bool {
        stage.isPlayable || (!stage.isCleared && isRevealedByTransition(stage))
    }

    /// 이야기 시트(그리고 그 안의 도전 버튼)를 열 수 있는 카드인가. 2026-10-21
    /// 도전 중에는 지금 도전할 단계만 — 깬 단계를 열면 시트의 시작 버튼으로 같은 단계를 다시 도전하게 되고
    /// 크레딧까지 나간다. 여자친구는 단계가 만날 장소라 예전 그대로 연다.
    private func opensStory(_ stage: CallStage) -> Bool {
        isGirlfriend ? (stage.isUnlocked || stage.isCleared) : isEffectivelyPlayable(stage)
    }

    private var isGirlfriend: Bool { RelationshipStage.isGirlfriend(character.id) }

    // MARK: - Loading

    /// 카드가 트는 건 통화 클립이 아니라 그 단계의 미리보기 영상(`stage_preview`)이다.
    /// 프로필 영상과 같은 슬롯 계열이라, 1단계 카드는 대개 프로필에서 보던 그 영상이 그대로 돈다.
    private func loadCatalog() async {
        loadFailed = false
        catalog = nil
        callLocales = nil
        carouselPlaced = false
        clipURLs = [:]
        photoURLs = [:]
        stageStories = [:]

        do {
            guard let cid = Int(character.id) else { throw URLError(.badURL) }
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            let loaded = try CallStageCatalog(validating: detail)
            guard !Task.isCancelled else { return }

            let authoritative = loaded.stages.filter(\.isUnlocked).map(\.index)
            if authoritative != detail.availableStages.sorted() {
                AppTrace.send(
                    "스테이지 계약 불일치 cid=\(cid) stages=\(authoritative) available=\(detail.availableStages)"
                )
            }

            RelationshipStage.apply(characterID: character.id, detail: detail)
            callLocales = detail.callLocales
            catalog = loaded
            // 성공 직후에는 서버상 현재 단계(이미 다음 단계)가 아니라 방금 완료한
            // 카드에서 출발해야 CLEAR → 다음 카드 해금의 순서가 보인다.
            let transitionStart = unlockTransition.flatMap {
                loaded.stage(index: $0.completedStageIndex)
            }
            let start = transitionStart
                ?? loaded.firstPlayable
                ?? loaded.stages.last(where: \.isUnlocked)
                ?? loaded.stages.first
            centeredID = start?.id
            scrollID = start?.id
            applyArtwork(from: detail, challenge: start)
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
            AppTrace.record(error, context: "스테이지 카탈로그 cid=\(character.id)")
        }
    }

    private func applyArtwork(
        from detail: CharacterProfileDetail,
        challenge: CallStage?
    ) {
        posterURL = detail.photoURL
        stageStories = Dictionary(
            uniqueKeysWithValues: detail.stages.compactMap { option in
                option.story.map { (option.index, $0) }
            }
        )
        photoURLs = Dictionary(
            uniqueKeysWithValues: detail.stages.compactMap { option in
                option.photo.map { (option.index, $0) }
            }
        )
        stageIntros = Dictionary(
            uniqueKeysWithValues: detail.stages.compactMap { option in
                let pages = option.introPages
                return pages.isEmpty ? nil : (option.index, pages)
            }
        )
        stagePanels = Dictionary(
            uniqueKeysWithValues: detail.stages.compactMap { option in
                let panels = option.panels
                return panels.isEmpty ? nil : (option.index, panels)
            }
        )

        // 단계 영상 주소만 들고 있는다. 카드에서는 틀지 않으므로 여기서 미리 받지 않고,
        // 그 단계의 이야기 시트를 여는 순간(storyStage) 받기 시작한다.
        var urls: [Int: URL] = [:]
        for option in detail.stages {
            if let url = detail.stagePreviewURL(stage: option.index) {
                urls[option.index] = url
            }
        }
        clipURLs = urls
    }

    /// 성공 결과 화면 다음에 이어지는 자동 연출.
    ///
    /// 서버 카탈로그는 진입 시점에 이미 `완료됨/열림` 상태다. 모델을 거짓 값으로
    /// 바꾸지 않고, 이 짧은 구간 동안에만 새 카드를 잠금처럼 덮어 순서를 만든다.
    @MainActor
    private func playUnlockTransitionIfNeeded() async {
        guard !didPlayUnlockTransition,
              let pendingUnlock = unlockTransition,
              let catalog else { return }
        guard let completed = catalog.stage(index: pendingUnlock.completedStageIndex),
              let unlocked = catalog.stage(index: pendingUnlock.unlockedStageIndex) else {
            onUnlockAnimationFinished()
            return
        }

        didPlayUnlockTransition = true
        unlockPhase = .preparing
        centeredID = completed.id
        scrollID = completed.id

        do {
            try await Task.sleep(for: .milliseconds(420))
            withAnimation(.spring(response: 0.42, dampingFraction: 0.68)) {
                unlockPhase = .clearing
            }

            try await Task.sleep(for: .milliseconds(1_650))

            withAnimation(.spring(response: 0.86, dampingFraction: 0.88)) {
                unlockPhase = .sliding
                scrollID = unlocked.id
            }

            try await Task.sleep(for: .milliseconds(920))
            centeredID = unlocked.id
            withAnimation(.spring(response: 0.46, dampingFraction: 0.66)) {
                unlockPhase = .unlocking
            }

            try await Task.sleep(for: .milliseconds(1_400))
            withAnimation(.spring(response: 0.56, dampingFraction: 0.84)) {
                unlockPhase = .revealed
            }

            try await Task.sleep(for: .milliseconds(360))
            onUnlockAnimationFinished()
        } catch {
            // 화면을 나가 Task가 취소된 경우에는 부모 상태를 건드리지 않는다.
        }
    }
}
