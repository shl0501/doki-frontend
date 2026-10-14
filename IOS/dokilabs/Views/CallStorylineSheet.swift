import SwiftUI

/// 통화 직전의 이야기에 집중하는 전체 화면. 끝까지 읽거나 명시적으로 건너뛰어 통화한다.
struct CallStorylineSheet: View {
    let character: Character
    let stage: CallStage
    var serverStory: String? = nil
    var introPages: [StageIntroPage] = []
    var introPanels: [StageIntroPanel] = []
    var stagePhoto: URL? = nil
    var stageVideo: URL? = nil
    /// 사진 채팅 화면의 그녀 프로필 원형. 없으면 마지막 장면 사진을 쓴다.
    var profilePhoto: URL? = nil
    var startRequestPending = false
    var onClose: (() -> Void)? = nil
    let onStart: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var finished = false
    @State private var phase = "cover"
    @State private var introIndex = 0
    @State private var started = false
    @State private var warmTask: Task<Void, Never>?
    private var presentation: StageIntroPresentation? { panels.compactMap(\.presentation).first }
    private var prologue: [StageIntroPanel] { StageIntroFlow.prologue(panels) }
    private var feed: [StageIntroPanel] { StageIntroFlow.feed(panels) }
    private var currentPhase: String { presentation == nil ? "story" : phase }
    /// 서버가 스테이지별로 켜는 사진 채팅 화면. 값이 없으면 예전 화면 그대로다.
    private var isPhotoChat: Bool { presentation?.layout == "photo_chat" }
    private var arrival: StageIntroPanel? { panels.first { $0.type == "ARRIVAL" } }
    private var firstPhoto: URL? { panels.first { $0.type == "PHOTO" }?.imageURL ?? stagePhoto }
    private var lastPhoto: URL? { panels.last { $0.type == "PHOTO" }?.imageURL ?? stagePhoto }
    private func startMeeting() { guard stage.isPlayable, !started else { return }; started = true; onStart() }
    private func warmCallClips() {
        guard warmTask == nil, let cid = Int(character.id) else { return }
        warmTask = Task {
            do {
                let clips = try await CallClipsAPI.fetch(characterID: cid, stage: stage.index)
                let actions = (try? await CallActionAPI.fetch(characterID: cid, stage: stage.index)) ?? []
                guard !Task.isCancelled else { return }
                let ordered = clips.greetingURLs + clips.idleURLs(mood: "good") + clips.speakingURLs
                    + actions.compactMap(\.videoURL) + clips.backgroundURLs(mood: "good")
                var seen = Set<URL>()
                CallMediaCache.shared.startDraining(ordered.filter { seen.insert($0).inserted })
            } catch { return }
        }
    }
    private func goBack() {
        switch currentPhase {
        case "arrival": phase = "story"
        case "story" where presentation != nil && !prologue.isEmpty: introIndex = prologue.count - 1; phase = "prologue"
        case "prologue" where introIndex > 0: introIndex -= 1
        case "prologue": phase = "cover"
        default:
            warmTask?.cancel()
            CallMediaCache.shared.stopDraining()
            if let onClose { onClose() } else { dismiss() }
        }
    }

    private var panels: [StageIntroPanel] {
        if !introPanels.isEmpty { return introPanels.sorted { $0.no < $1.no } }
        let lines: [String]
        if !introPages.isEmpty {
            lines = introPages.map { [$0.title, $0.body ?? ""].filter { !$0.isEmpty }.joined(separator: "\n") }
        } else if let text = serverStory, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines = text.components(separatedBy: "\n\n").filter { !$0.isEmpty }
        } else {
            let story = CallStoryline.of(stage: stage, characterName: character.name)
            lines = [story.logline] + story.beats
        }
        return lines.enumerated().map { StageIntroPanel(no: $0.offset, type: "MONOLOGUE", text: $0.element, image: nil) }
    }

    var body: some View {
        Group {
            if isPhotoChat, phase == "photoChat", let presentation {
                PhotoChatStoryView(
                    characterName: character.name, presentation: presentation, panels: panels,
                    avatar: profilePhoto, fallbackPhoto: stagePhoto,
                    canStart: stage.isPlayable, isCleared: stage.isCleared, started: started,
                    onStart: startMeeting,
                    // 다시 들어오면 처음(표지)부터.
                    onBack: { phase = "cover" }
                )
            } else {
                legacyBody
            }
        }
        .onChange(of: panels) { _, _ in phase = "cover"; introIndex = 0; finished = false; started = false }
        .onChange(of: startRequestPending) { _, pending in
            // 마이크 안내에서 취소하면 같은 장면에서 다시 대화하기를 누를 수 있다.
            if !pending { started = false }
        }
        .onAppear { if presentation == nil { warmCallClips() } }
        .onChange(of: phase) { _, newPhase in
            if newPhase == "cover" && !started {
                warmTask?.cancel()
                warmTask = nil
                CallMediaCache.shared.stopDraining()
            }
        }
        .onDisappear {
            if !started {
                warmTask?.cancel()
                CallMediaCache.shared.stopDraining()
            }
        }
    }

    private var legacyBody: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: goBack) {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("뒤로가기")
                .accessibilityIdentifier("stage-intro-back")
                Spacer()
                Text(currentPhase == "prologue" ? presentation?.place ?? character.name : character.name).font(.app(17, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)

            ZStack {
                StageIntroPanelsView(panels: feed, finished: $finished, characterName: character.name, isActive: currentPhase == "story")
                    .opacity(currentPhase == "story" ? 1 : 0).allowsHitTesting(currentPhase == "story").accessibilityHidden(currentPhase != "story")
                if let presentation, currentPhase == "cover" || currentPhase == "prologue" {
                    StageOpeningView(presentation: presentation, photo: firstPhoto, characterName: character.name, stageNo: stage.index,
                        intro: currentPhase == "prologue" && prologue.indices.contains(introIndex) ? prologue[introIndex].text : nil,
                        introIndex: introIndex, introCount: prologue.count, inner: !feed.contains { $0.type == "MESSAGE" }, pink: isPhotoChat,
                        video: isPhotoChat ? stageVideo : nil,
                        onNext: {
                            if currentPhase == "cover" {
                                warmCallClips()
                                if isPhotoChat { phase = "photoChat" }
                                else { introIndex = 0; phase = prologue.isEmpty ? "story" : "prologue" }
                            }
                            else if introIndex + 1 < prologue.count { introIndex += 1 }
                            else { phase = "story" }
                        }, onSkip: { warmCallClips(); phase = "story" })
                }
                if currentPhase == "arrival", let arrival {
                ZStack {
                    if let lastPhoto {
                        CachedAsyncImage(url: lastPhoto) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                            .clipped().blur(radius: 4)
                    }
                    Color(red: 0.08, green: 0.14, blue: 0.10).opacity(0.9)
                    VStack(spacing: 25) {
                        Text(arrival.label ?? "").font(.app(12)).foregroundStyle(.white.opacity(0.65))
                        Text(arrival.text ?? "").font(.app(22)).lineSpacing(10).multilineTextAlignment(.center)
                        Text("이제, 같은 자리에서").font(.app(12)).foregroundStyle(.white.opacity(0.6))
                    }.padding(30).foregroundStyle(.white)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                }
            }

            if currentPhase == "story" || currentPhase == "arrival" {
            VStack(spacing: 2) {
                if !finished {
                    Text("아래로 내려 이야기를 끝까지 읽어보세요")
                        .font(.app(12)).foregroundStyle(.white.opacity(0.65))
                        .padding(.bottom, 10)
                }
                Button { if arrival != nil && currentPhase == "story" { phase = "arrival" } else { startMeeting() } } label: {
                    Text(primaryActionTitle)
                        .font(.app(17, weight: .bold))
                        .frame(maxWidth: .infinity).frame(minHeight: 56)
                        .foregroundStyle(.white.opacity(canStart ? 1 : 0.45))
                        .background(canStart ? (arrival != nil ? Color(red: 0.35, green: 0.48, blue: 0.27) : AppTheme.romancePink) : .white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .disabled(!canStart || started)
                .accessibilityIdentifier("stage-intro-call")
                Button(LocalizedStringKey(arrival != nil ? "이야기 건너뛰고 만나기" : "건너뛰고 통화하기"), action: startMeeting)
                    .font(.app(13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(minHeight: 44)
                    .disabled(!stage.isPlayable || started)
                    .accessibilityIdentifier("stage-intro-skip")
            }
            .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 4)
            }
        }
        .background {
            LinearGradient(colors: [Color(red: 0.10, green: 0.08, blue: 0.13), Color(red: 0.055, green: 0.05, blue: 0.075)],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
        }
    }

    private var primaryActionTitle: String {
        if stage.isPlayable, let arrival {
            if currentPhase == "arrival", let action = arrival.actionText { return action }
            return NSLocalizedString("만나러 가기", comment: "Story arrival")
        }
        return NSLocalizedString(stage.isPlayable ? "통화하기" : (stage.isCleared ? "클리어한 이야기예요" : "아직 잠긴 이야기예요"), comment: "Story action")
    }

    private var canStart: Bool { stage.isPlayable && finished }
}

/// The approved cover and its prologue cards are separate from the message feed.
private struct StageOpeningView: View {
    let presentation: StageIntroPresentation
    let photo: URL?
    let characterName: String
    let stageNo: Int
    let intro: String?
    let introIndex: Int
    let introCount: Int
    let inner: Bool
    /// photo_chat 스테이지의 표지는 초록 테마 대신 어두운 바탕 + 앱 분홍을 쓴다.
    var pink = false
    /// photo_chat 표지에서만: 그 단계 영상을 소리 없이 반복해 깐다. 사진은 재생 실패 시에만 대체한다.
    var video: URL? = nil
    let onNext: () -> Void
    let onSkip: () -> Void
    @State private var videoReady = false
    @State private var videoFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var usesCoverVideo: Bool { video != nil && intro == nil && !reduceMotion }
    private var green: Color { pink ? .white : Color(red: 0.73, green: 0.81, blue: 0.63) }
    private var night: Color { Color(red: 0.047, green: 0.051, blue: 0.063) } // #0C0D10
    private var shade: [Color] {
        if pink && intro == nil { return [.clear, night.opacity(0.8), night] }
        return intro == nil ? [.black.opacity(0.1), Color(red: 0.08, green: 0.16, blue: 0.10).opacity(0.55), Color(red: 0.08, green: 0.16, blue: 0.10)] : [Color(red: 0.11, green: 0.17, blue: 0.13).opacity(0.8), Color(red: 0.08, green: 0.16, blue: 0.10)]
    }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let photo, !usesCoverVideo || videoFailed {
                    CachedAsyncImage(url: photo) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                        .blur(radius: intro == nil ? 0 : 7).opacity(intro == nil ? 1 : 0.3)
                }
                if let video, usesCoverVideo, !videoFailed {
                    // 영상 첫 프레임이 표시될 때까지 중립 배경을 유지한다.
                    // 이야기 사진을 포스터로 쓰면 사진 → 다른 영상 장면으로 한 번 튄다.
                    RemoteVideoPlayerView(
                        videoURL: video, isPlaying: true, isMuted: true,
                        onReadyForDisplay: { ready in if videoReady != ready { videoReady = ready } },
                        onPlaybackFailure: { videoFailed = true }
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    .opacity(videoReady ? 1 : 0)
                    .animation(.easeIn(duration: 0.18), value: videoReady)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    if !videoReady {
                        ProgressView().tint(.white.opacity(0.6)).accessibilityLabel(LocaleStore.text("영상 준비 중"))
                    }
                }
                LinearGradient(colors: shade, startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    if let intro {
                        VStack(spacing: 25) {
                            Text(presentation.time).font(.app(10)).tracking(2).foregroundStyle(green.opacity(0.75))
                            Rectangle().fill(green.opacity(0.4)).frame(width: 28, height: 1)
                            Text(intro).font(.app(20)).lineSpacing(12).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 7) { ForEach(0..<introCount, id: \.self) { i in Circle().fill(green.opacity(i <= introIndex ? 1 : 0.25)).frame(width: 5, height: 5) } }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        HStack { (pink ? AnyView(HStack(spacing: 0) { Text(verbatim: "ping"); Text(verbatim: ".").foregroundStyle(AppTheme.romancePink) }) : AnyView(Text("ping."))).font(.app(30, weight: .semibold)); Spacer(); Text("\(characterName) · \(String(format: "%02d", stageNo))").font(.app(10)) }
                        Spacer(minLength: 30)
                        Text(presentation.relationship).font(.app(11)).tracking(2).foregroundStyle(green)
                        Text(presentation.title).font(.app(31)).lineSpacing(5).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                        Text(presentation.subtitle).font(.app(12)).lineSpacing(6).foregroundStyle(green.opacity(0.8)).padding(.top, 13).padding(.bottom, 28)
                    }
                    Button(action: onNext) {
                        HStack {
                            Text(LocalizedStringKey(intro == nil ? "이야기 시작하기" : introIndex + 1 < introCount ? "계속 읽기" : inner ? "그날의 장면 보기" : "도착한 메시지 보기"))
                            Spacer(); Image(systemName: intro == nil && !pink ? "arrow.up.right" : "arrow.right")
                        }.font(.app(14, weight: .semibold)).padding(18).frame(maxWidth: .infinity)
                            .foregroundStyle(pink ? Color.white : Color(red: 0.14, green: 0.21, blue: 0.11))
                            .background(pink ? AppTheme.romancePink : green, in: RoundedRectangle(cornerRadius: pink ? 14 : 15))
                    }.buttonStyle(.plain).accessibilityIdentifier(intro == nil ? "stage-intro-begin" : "stage-intro-continue")
                    if intro != nil {
                        Button(LocalizedStringKey(inner ? "장면으로 바로 가기" : "대화로 바로 가기"), action: onSkip)
                            .font(.app(11)).foregroundStyle(green.opacity(0.7)).frame(maxWidth: .infinity).frame(minHeight: 44)
                    } else {
                        Text("그녀와 나 사이, 새로운 한 장면.").font(.app(10)).foregroundStyle(green.opacity(0.65)).frame(maxWidth: .infinity).padding(.top, 18)
                    }
                }.padding(28).foregroundStyle(pink ? Color.white : Color(red: 0.89, green: 0.94, blue: 0.84))
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
                .background(night)
        }
        .onChange(of: video) { _, _ in videoReady = false; videoFailed = false }
        .onChange(of: intro) { _, _ in videoReady = false; videoFailed = false }
    }
}
