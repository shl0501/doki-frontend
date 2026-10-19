import SwiftUI
import UIKit

/// 만남 전 이야기 · 사진 채팅(photo_chat) 화면.
///
/// `presentation.layout == "photo_chat"` 인 스테이지에서 표지 다음을 맡는다.
/// 검은 화면 독백 → 알림 배너 → 흰 채팅방 → 첫 사진이 화면 가득 펼쳐짐 → 사진 위 자막 → 그녀의 첫마디 → 받기.
/// 무엇을 어떤 순서로 보여 줄지는 전부 서버 패널이 정한다 — 앱은 렌더러다(docs/specs/2026-10-05-stage-photo-chat.md).
/// 모르는 패널 타입은 조용히 건너뛴다. 화면을 떠나면 `.task` 취소로 타임라인이 멈춘다.
struct PhotoChatStoryView: View {
    let characterName: String
    let avatar: URL?
    let canStart: Bool
    let isCleared: Bool
    let started: Bool
    let onStart: () -> Void
    let onBack: () -> Void
    private let prefetch: [URL]
    private let autoplay: Bool

    @State private var runner: PhotoChatRunner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(characterName: String, presentation: StageIntroPresentation, panels: [StageIntroPanel], avatar: URL?,
         fallbackPhoto: URL?, canStart: Bool, isCleared: Bool, started: Bool, autoplay: Bool = false,
         onStart: @escaping () -> Void, onBack: @escaping () -> Void) {
        self.characterName = characterName
        self.canStart = canStart
        self.isCleared = isCleared
        self.started = started
        self.onStart = onStart
        self.onBack = onBack
        self.autoplay = autoplay
        let sorted = panels.sorted { $0.no < $1.no }
        let prologue = StageIntroFlow.prologue(sorted).map { $0.text ?? "" }.filter { !$0.isEmpty }
        let feed = StageIntroFlow.known(StageIntroFlow.feed(sorted))
        // 프로필 사진 패널(profile)은 장면 사진이 아니다 — 장면 목록에서 빼고, 그녀의 프로필 원형에 쓴다.
        let photos = feed.filter { $0.type == "PHOTO" && !$0.isProfilePhoto }.compactMap(\.imageURL)
        let profilePhoto = feed.first { $0.isProfilePhoto && $0.imageURL != nil }?.imageURL
        self.avatar = profilePhoto ?? avatar ?? photos.last ?? fallbackPhoto
        // 장면에 들어갈 사진: 마지막 PHOTO → 무대 사진 → 프로필 사진. 셋 다 없으면 어두운 배경.
        let scenePhoto = photos.last ?? fallbackPhoto ?? avatar
        var urls = photos
        if let scenePhoto, !urls.contains(scenePhoto) { urls.append(scenePhoto) }
        // 펼칠 때 바로 보이게 프로필 사진도 미리 받는다.
        if let profilePhoto, !urls.contains(profilePhoto) { urls.append(profilePhoto) }
        self.prefetch = urls
        _runner = State(initialValue: PhotoChatRunner(
            prologue: prologue, feed: feed, chipTime: presentation.time, endingLine: presentation.endingLine,
            timing: PhotoChatTiming(presentation.timing), fallbackPhoto: scenePhoto))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if runner.mode == .scene {
                if runner.sceneURL == nil { DarkBackdrop().transition(.opacity) }
                SceneBackdrop(runner: runner)
            }
            switch runner.mode {
            case .prologue: PrologueLayer(runner: runner, characterName: characterName, avatar: avatar, canStart: canStart,
                                          started: started, onSkip: onStart, onBack: onBack)
                .transition(.opacity)
            case .chat: ChatLayer(runner: runner, characterName: characterName, avatar: avatar, canStart: canStart,
                                 started: started, onSkip: onStart, onBack: onBack)
                .transition(.opacity)
            case .scene: SceneLayer(runner: runner, canStart: canStart, isCleared: isCleared, started: started,
                                    onStart: onStart, onBack: onBack)
            }
            ExpandingPhoto(runner: runner)
            ProfilePeek(runner: runner, characterName: characterName)
            // 채팅방 밖(어두운 화면·장면)의 답장 시트. 채팅방 안 시트는 ChatLayer 가 아래 칸에 그린다.
            if runner.mode != .chat, let choices = runner.choices {
                VStack(spacing: 0) {
                    Spacer()
                    ReplySheet(runner: runner, choices: choices, name: characterName, avatar: avatar, title: runner.choiceTitle)
                        .environment(\.colorScheme, .light)
                }
                .transition(.move(edge: .bottom))
                .zIndex(2)
            }
        }
        // 흰 채팅방에서는 상태 막대 글자가 어둡게 보여야 한다.
        .preferredColorScheme(runner.mode == .chat ? .light : .dark)
        .task {
            runner.reduceMotion = reduceMotion
            await runner.run(prefetch: prefetch, autoplay: autoplay)
        }
        .onChange(of: reduceMotion) { _, value in runner.reduceMotion = value }
    }
}

// MARK: - Timing

/// 서버 `presentation.timing` 이 덮어쓰는 속도(ms). 모르는 키는 무시한다.
struct PhotoChatTiming: Equatable {
    var typing = 600
    var messageGap = 900
    var char = 45
    var subChar = 45
    var prologueHold = 1000
    var subHold = 900
    var photoLoading = 1300
    var photoHold = 900
    var expand = 750
    var crossfade = 1600
    var choiceConfirm = 320
    /// 첫마디(ending) 글자 속도.
    var endingChar = 45
    /// 프롤로그 글 지우는 간격. 0 이면 한 번에 비운다, 0보다 크면 그 간격으로 뒤에서부터 한 글자씩(예전 방식).
    var eraseChar = 0

    init(_ overrides: [String: Int]? = nil) {
        for (key, value) in overrides ?? [:] where value >= 0 {
            switch key {
            case "typing_ms": typing = value
            case "message_gap_ms": messageGap = value
            case "char_ms": char = value
            case "sub_char_ms": subChar = value
            case "prologue_hold_ms": prologueHold = value
            case "sub_hold_ms": subHold = value
            case "photo_loading_ms": photoLoading = value
            case "photo_hold_ms": photoHold = value
            case "expand_ms": expand = value
            case "crossfade_ms": crossfade = value
            case "choice_confirm_ms": choiceConfirm = value
            case "ending_char_ms": endingChar = value
            case "erase_char_ms": eraseChar = value
            default: continue
            }
        }
    }
}

// MARK: - Timeline

struct PhotoChatItem: Identifiable, Equatable {
    enum Kind { case time, her, me, think, photo }
    let id: Int
    let kind: Kind
    var text = ""
    var time: String?
    var url: URL?
    var loading = false
}

/// 타임라인 하나를 끝까지 돌리는 상태 기계. 기다림은 전부 `Task.sleep` 이라 취소되면 그 자리에서 멈춘다.
@Observable
final class PhotoChatRunner {
    enum Mode { case prologue, chat, scene }

    @ObservationIgnored let prologue: [String]
    @ObservationIgnored let feed: [StageIntroPanel]
    @ObservationIgnored let chipTime: String
    @ObservationIgnored let endingLine: String?
    @ObservationIgnored let timing: PhotoChatTiming
    @ObservationIgnored let fallbackPhoto: URL?
    @ObservationIgnored var reduceMotion = false
    /// 사진 메시지 말풍선의 화면 좌표. 펼치기가 여기서 시작한다.
    @ObservationIgnored var photoFrame: CGRect = .zero

    private(set) var mode: Mode = .prologue
    private(set) var prologueText = ""
    private(set) var thump = 0
    private(set) var banner: String?
    private(set) var items: [PhotoChatItem] = []
    private(set) var typingDots = false
    private(set) var choices: [StageIntroChoice]?
    /// 채팅 없는 편의 답장 시트 머리말(패널 text). nil 이면 "{이름}에게 보낼 말".
    private(set) var choiceTitle: String?
    private(set) var chosen: Int?
    private(set) var expandingURL: URL?
    private(set) var expanded = false
    private(set) var sceneURL: URL?
    private(set) var subtitle = ""
    private(set) var subtitleQuoted = false
    private(set) var subtitleLarge = false
    private(set) var subtitleVisible = true
    private(set) var showAccept = false
    private(set) var images: [URL: UIImage] = [:]
    /// 프로필 훔쳐보기: 맥박치는 그녀 프로필 원형(말풍선 id)과 안내 칩.
    private(set) var peekID: Int?
    private(set) var peekHint = false
    /// 원형을 누른 자리에 퍼지는 흰 원(말풍선 id).
    private(set) var rippleID: Int?
    /// 펼쳐진(펼쳐지는) 프로필 사진. nil 이면 덮개 없음.
    private(set) var profileURL: URL?
    private(set) var profileInfo: StageIntroPanelProfile?
    private(set) var profileExpanded = false
    private(set) var profileDetails = false
    /// 말풍선 옆 프로필 원형의 화면 좌표(말풍선 id 별). 프로필 펼치기가 여기서 시작한다.
    @ObservationIgnored var avatarFrames: [Int: CGRect] = [:]
    @ObservationIgnored private(set) var profileFrame: CGRect = .zero

    @ObservationIgnored private var failed: Set<URL> = []
    @ObservationIgnored private var skip = false
    @ObservationIgnored private var tapWaiting = false
    @ObservationIgnored private var graceUntil = Date.distantPast
    @ObservationIgnored private var tapped = false
    @ObservationIgnored private var bannerTapped = false
    @ObservationIgnored private var avatarTapped = false
    @ObservationIgnored private var profileClosable = false
    @ObservationIgnored private var profileTapped = false
    @ObservationIgnored private var peeking = false
    @ObservationIgnored private var picked: Int?
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var done = false
    @ObservationIgnored private var clock: (hour: Int, minute: Int)?
    /// 본편에 MESSAGE 가 있는가. 없으면(서로 연락처를 모르는 첫 만남) 배너·채팅방 없이 어두운 화면에 머문다.
    private var hasChat: Bool { feed.contains { $0.type == "MESSAGE" } }
    /// 채팅 속 속마음 말풍선이 머무는 시간. 승인 시안 값(서버 timing 키 없음).
    private let thinkHold = 2200

    init(prologue: [String], feed: [StageIntroPanel], chipTime: String, endingLine: String?, timing: PhotoChatTiming, fallbackPhoto: URL?) {
        self.prologue = prologue
        self.feed = feed
        self.chipTime = chipTime
        self.endingLine = endingLine
        self.timing = timing
        self.fallbackPhoto = fallbackPhoto
        if let regex = try? Regex(#"(\d{1,2}):(\d{2})"#), let match = chipTime.firstMatch(of: regex),
           let h = match[1].substring.flatMap({ Int($0) }), let m = match[2].substring.flatMap({ Int($0) }) {
            clock = (h, m)
        }
    }

    // 입력
    /// 글이 써지는 중이면 그 글을 바로 다 보여 주고, 프롤로그가 머무는 중이면 다음 문장으로 넘긴다.
    /// 프로필 원형을 기다리는 동안·펼친 동안에는 아무 일도 하지 않는다(원형·덮개를 눌러야 진행).
    func tap() {
        guard !peeking else { return }
        // 다 써진 글을 눌러 넘긴 직후의 탭(연타)은 무시한다 — 다음 글이 한 번에 뜨지 않고 써지게(웹 TAP_GRACE_MS).
        if Date() < graceUntil { return }
        if tapWaiting { tapped = true; graceUntil = Date().addingTimeInterval(0.7) } else { skip = true }
    }
    func tapAvatar(_ id: Int) { if id == peekID { avatarTapped = true } }
    /// 다 펼친 뒤(560ms 이후)의 탭만 닫는다. 펼쳐지는 중의 탭은 무시.
    func tapProfile() { if profileClosable { profileTapped = true } }
    func tapBanner() { bannerTapped = true }
    func choose(_ index: Int) {
        guard let choices, choices.indices.contains(index), chosen == nil, picked == nil else { return }
        picked = index
    }

    func run(prefetch urls: [URL], autoplay: Bool) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.prefetch(urls) }
            group.addTask {
                do { try await self.timeline() } catch {}
                await self.finish()
            }
            #if DEBUG
            if autoplay { group.addTask { try? await self.autoplayLoop() } }
            #endif
        }
    }

    private func finish() { done = true }

    private func prefetch(_ urls: [URL]) async {
        await withTaskGroup(of: (URL, UIImage?).self) { group in
            for url in urls { group.addTask { (url, await ImageCache.shared.load(url)) } }
            for await (url, image) in group {
                if let image { images[url] = image } else { failed.insert(url) }
            }
        }
    }

    // MARK: 흐름

    private func timeline() async throws {
        try await pause(400)
        for line in prologue { try await darkLine(line) }

        if hasChat, let first = feed.first(where: { $0.type == "MESSAGE" })?.text, !first.isEmpty {
            try await pause(300)
            bannerTapped = false
            withAnimation(motion(.timingCurve(0.22, 1, 0.36, 1, duration: 0.9))) { banner = first }
            while !bannerTapped { try await pause(30) }
        }
        if hasChat {
            withAnimation(motion(.easeInOut(duration: 0.35))) { mode = .chat; banner = nil }
            try await pause(500)
            if !chipTime.isEmpty { push(.time, chipTime); try await pause(300) }
        }

        for panel in feed {
            switch panel.type {
            case "MESSAGE":
                guard let text = panel.text, !text.isEmpty else { continue }
                if mode == .chat { try await her(text) }
                else if mode == .prologue { try await darkLine("“\(text)”") }
                else { try await caption(text, quoted: true) }
            case "MONOLOGUE", "TRANSITION":
                guard let text = panel.text, !text.isEmpty else { continue }
                if mode == .chat { push(.think, text); try await pause(thinkHold) }
                else if mode == .prologue { try await darkLine(text) }
                else { try await caption(text) }
            case "CHOICE":
                guard let options = panel.choices, options.count >= 2 else { continue }
                let answer = try await pick(options, title: hasChat ? nil : panel.text)
                let inner = answer.responseType == "MONOLOGUE"
                if mode == .prologue {
                    // 채팅 없는 편: 고른 문장과 반응을 가운데 글로 차례로 쓴다.
                    try await darkLine(answer.text)
                    if !answer.response.isEmpty { try await darkLine(inner ? answer.response : "“\(answer.response)”") }
                } else if mode == .chat {
                    push(.me, answer.text, time: nextTime())
                    try await pause(500)
                    if answer.response.isEmpty {}
                    else if inner { push(.think, answer.response); try await pause(thinkHold) } else { try await her(answer.response) }
                } else {
                    // 웹: 고른 말 → 반응을 자막으로 차례로. 그녀에게 건넨 말(반응이 MESSAGE)일 때만 따옴표.
                    try await caption(answer.text, quoted: !inner)
                    if !answer.response.isEmpty { try await caption(answer.response, quoted: !inner) }
                }
            case "PHOTO":
                guard let url = panel.imageURL else { continue }
                if let profile = panel.profile {
                    // 프로필 사진은 채팅방에서만 훔쳐본다. 프롤로그·장면에서는 건너뛴다.
                    if mode == .chat { try await pause(600); try await peekProfile(url, profile) }
                    continue
                }
                if mode == .chat { try await sendPhoto(url) }
                else if mode == .prologue { try await revealFromDark(url) }
                else { try await crossfade(to: url) }
            case "ARRIVAL":
                try await ending(arrival: panel.text)
                return
            default:
                continue
            }
        }
        try await ending(arrival: nil)
    }

    private func her(_ text: String) async throws {
        withAnimation(motion(.easeOut(duration: 0.25))) { typingDots = true }
        try await pause(timing.typing)
        push(.her, text, time: nextTime())
        try await pause(timing.messageGap)
    }

    private func pick(_ options: [StageIntroChoice], title: String? = nil) async throws -> StageIntroChoice {
        picked = nil
        chosen = nil
        choiceTitle = title
        withAnimation(motion(.timingCurve(0.22, 1, 0.36, 1, duration: 0.45))) { choices = options }
        while picked == nil { try await pause(30) }
        let index = picked ?? 0
        withAnimation(.easeOut(duration: 0.15)) { chosen = index }
        try await pause(timing.choiceConfirm)
        withAnimation(motion(.easeInOut(duration: 0.3))) { choices = nil }
        picked = nil
        return options[index]
    }

    /// 어두운 화면 가운데 글 한 문장. 앞 문장이 있으면 한 번에 비우고 쓴다(프롤로그와 같다).
    private func darkLine(_ text: String) async throws {
        guard !text.isEmpty else { return }
        try await clearDark()
        try await type(text, speed: timing.char, pop: true) { prologueText = $0 }
        // 머무는 중 누르면 바로 다음 글로 — 다음 글은 평소처럼 써진다(웹과 같다).
        _ = try await tapWait(timing.prologueHold)
    }

    /// 앞 문장을 한 번에 비우고 300ms 쉰다. 쉬는 중에 누르면 바로 다음 줄로.
    /// 서버 `erase_char_ms` 가 0보다 크면 그 간격으로 뒤에서부터 지운다(누르면 바로 비우고 쉬지 않는다). 웹 eraseDark 와 같다.
    private func clearDark() async throws {
        guard !prologueText.isEmpty else { return }
        if reduceMotion { prologueText = ""; return }
        skip = false
        if timing.eraseChar > 0 {
            // 다 보인 글부터 빈 글까지 한 걸음마다 쉰다(웹과 같은 횟수).
            var chars = Array(prologueText)
            while true {
                if skip { skip = false; prologueText = ""; return }
                prologueText = String(chars)
                try await pause(timing.eraseChar)
                if chars.isEmpty { break }
                chars.removeLast()
            }
        }
        prologueText = ""
        var left = 300
        while left > 0 && !skip { try await pause(min(15, left)); left -= 15 }
        skip = false
    }

    /// 채팅 없는 편의 첫 사진: 사진 메시지·펼치기 없이 어두운 화면에서 사진으로 밝아진다.
    /// 웹 revealScene: crossfade_ms(reduce motion 0) 뒤 400ms 더 쉰다.
    private func revealFromDark(_ url: URL?) async throws {
        try await clearDark()
        try await waitImage(url, upTo: 10_000)
        withAnimation(motion(.easeInOut(duration: Double(timing.crossfade) / 1000))) {
            mode = .scene; sceneURL = url
        }
        try await pause(reduceMotion ? 0 : timing.crossfade)
        try await pause(400)
    }

    /// 입력 중 → 흐린 사진 메시지(로딩) → 선명 → 말풍선 자리에서 화면 가득 펼침 → 장면 모드.
    private func sendPhoto(_ url: URL) async throws {
        // 웹 lastText: 마지막으로 쌓인 글(시간 칩 포함). 사진 말풍선은 글이 없어 건너뛴다.
        let last = items.last(where: { $0.kind != .photo })?.text.count ?? 0
        try await pause(max(900, last * 30))
        withAnimation(motion(.easeOut(duration: 0.25))) { typingDots = true }
        try await pause(timing.typing)
        push(.photo, time: nextTime(), url: url, loading: true)
        let id = nextID
        try await pause(timing.photoLoading)
        try await waitImage(url, upTo: 10_000)
        if let index = items.firstIndex(where: { $0.id == id }) {
            withAnimation(motion(.easeOut(duration: 0.5))) { items[index].loading = false }
        }
        // 흐림이 걷히는 0.5s + photo_hold_ms (웹과 같다)
        try await pause(500 + timing.photoHold)

        if !reduceMotion, images[url] != nil, photoFrame.width > 0 {
            expanded = false
            expandingURL = url
            try await pause(40) // 펼칠 사진이 말풍선 자리에 먼저 한 번 그려지게
            withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: Double(timing.expand) / 1000)) { expanded = true }
            try await pause(timing.expand)
        }
        var cut = Transaction()
        cut.disablesAnimations = true
        withTransaction(cut) {
            mode = .scene
            sceneURL = url
            items = []
            typingDots = false
            expandingURL = nil
            expanded = false
        }
        try await pause(400)
    }

    /// 프로필 훔쳐보기: 가장 최근 그녀 말풍선의 프로필 원형이 맥박치고 → 누르면 그 자리에서 화면 가득 펼쳐지고
    /// → 다 펼친 뒤 아무 데나 누르면 원형 자리로 줄어든다. 그녀 말풍선이 하나도 없으면 건너뛴다.
    private func peekProfile(_ url: URL, _ profile: StageIntroPanelProfile) async throws {
        guard let target = items.last(where: { $0.kind == .her || $0.kind == .photo })?.id else { return }
        peeking = true
        defer { peeking = false }
        avatarTapped = false
        withAnimation(motion(.easeOut(duration: 0.45)) ?? .easeOut(duration: 0.2)) { peekID = target; peekHint = true }
        while !avatarTapped { try await pause(30) }
        avatarTapped = false

        if !reduceMotion { rippleID = target }
        withAnimation(.easeOut(duration: 0.2)) { peekHint = false }
        try await pause(reduceMotion ? 0 : 220)
        peekID = nil
        try await waitImage(url, upTo: 6000)

        profileFrame = avatarFrames[target] ?? .zero
        profileInfo = profile
        profileExpanded = false
        profileDetails = false
        profileTapped = false
        profileClosable = false
        profileURL = url
        rippleID = nil
        if reduceMotion || profileFrame.width == 0 {
            withAnimation(.easeInOut(duration: 0.25)) { profileExpanded = true; profileDetails = true }
        } else {
            try await pause(40) // 원형 자리에 먼저 한 번 그려지게
            withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: 0.55)) { profileExpanded = true }
            withAnimation(.easeOut(duration: 0.25).delay(0.35)) { profileDetails = true }
        }
        try await pause(560)
        profileClosable = true
        while !profileTapped { try await pause(30) }
        profileClosable = false
        profileTapped = false

        if reduceMotion || profileFrame.width == 0 {
            withAnimation(.easeInOut(duration: 0.25)) { profileExpanded = false; profileDetails = false }
            try await pause(250)
        } else {
            withAnimation(.easeOut(duration: 0.15)) { profileDetails = false }
            withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: 0.55)) { profileExpanded = false }
            try await pause(560)
        }
        var cut = Transaction()
        cut.disablesAnimations = true
        withTransaction(cut) { profileURL = nil; profileInfo = nil }
        try await pause(300)
    }

    private func crossfade(to url: URL) async throws {
        try await pause(300)
        try await waitImage(url, upTo: 10_000)
        withAnimation(motion(.easeInOut(duration: 0.6))) { subtitleVisible = false }
        withAnimation(motion(.easeInOut(duration: Double(timing.crossfade) / 1000))) { sceneURL = url }
        try await pause(900)
        subtitle = ""
        subtitleVisible = true
        try await pause(600)
    }

    /// 자막은 한 번에 하나. 앞 것이 남아 있으면 흐려지기 시작하고(0.6s) 400ms 뒤 새 글을 쓴다(웹과 같다).
    /// `hold` 를 주지 않으면 sub_hold_ms 를 머물고, 머무는 중 누르면 바로 다음 글로(웹 subtitle).
    private func caption(_ text: String, quoted: Bool = false, large: Bool = false, speed: Int? = nil, hold: Int? = nil) async throws {
        if !subtitle.isEmpty && subtitleVisible {
            withAnimation(motion(.easeInOut(duration: 0.6))) { subtitleVisible = false }
            try await pause(400)
        }
        subtitle = ""
        subtitleQuoted = quoted
        subtitleLarge = large
        subtitleVisible = true
        try await type(text, speed: speed ?? timing.subChar) { subtitle = $0 }
        if let hold { try await pause(hold) } else { _ = try await tapWait(timing.subHold) }
    }

    private func ending(arrival: String?) async throws {
        withAnimation(motion(.easeInOut(duration: 0.3))) { choices = nil }
        if mode == .prologue {
            // 채팅 없는 편: 어두운 화면이 걷히며 마지막 사진으로(웹 revealScene — crossfade_ms + 400).
            try await revealFromDark(fallbackPhoto)
        } else if mode != .scene {
            // 채팅방에서 바로 장면으로 바꾸고 600ms 쉰다(웹과 같다).
            try await waitImage(fallbackPhoto, upTo: 6000)
            withAnimation(motion(.easeInOut(duration: 0.6))) {
                mode = .scene; sceneURL = fallbackPhoto; items = []; typingDots = false
            }
            try await pause(600)
        }
        let arrivalText = arrival?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !arrivalText.isEmpty {
            // 웹: sub_hold_ms(누르면 깨움) 뒤 모자란 만큼 더 — 합쳐 max(1100, sub_hold_ms).
            try await caption(arrivalText)
            try await pause(max(0, 1100 - timing.subHold))
        }
        // 도착 자막이 없어도 웹처럼 700 + 250 을 쉰다. 흐려짐은 0.6s(웹 transition).
        withAnimation(motion(.easeInOut(duration: 0.6))) { subtitleVisible = false }
        try await pause(700)
        subtitle = ""
        subtitleVisible = true
        try await pause(250)
        if let line = endingLine?.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty {
            try await caption(line, quoted: true, large: true, speed: timing.endingChar, hold: 500)
        } else if !arrivalText.isEmpty {
            // ending_line 이 없는 편(하린 1~3): 도착 문장을 버튼 위 자리에 바로 다시 둔다(따옴표 없이, 써지지 않고) — 웹과 같다.
            subtitleQuoted = false
            subtitleLarge = false
            subtitle = arrivalText
        }
        withAnimation(motion(.timingCurve(0.22, 1, 0.36, 1, duration: 0.6))) { showAccept = true }
    }

    // MARK: 도구

    private func motion(_ animation: Animation) -> Animation? { reduceMotion ? nil : animation }

    private func pause(_ ms: Int) async throws {
        if ms > 0 { try await Task.sleep(for: .milliseconds(ms)) } else { try Task.checkCancellation() }
    }

    /// 머무는 동안 화면을 누르면 true.
    private func tapWait(_ ms: Int) async throws -> Bool {
        skip = false
        tapped = false
        tapWaiting = true
        defer { tapWaiting = false }
        var left = ms
        while left > 0 {
            if tapped { tapped = false; return true }
            try await pause(min(15, left))
            left -= 15
        }
        return false
    }

    /// 한 글자씩 쓴다(줄바꿈은 4배). 누르면 바로 다 보인다 — 프롤로그는 살짝 '쿵'.
    private func type(_ text: String, speed: Int, pop: Bool = false, into set: (String) -> Void) async throws {
        let chars = Array(text)
        skip = false
        if reduceMotion || chars.isEmpty || speed == 0 {
            set(text)
            return
        }
        for i in 1...chars.count {
            if skip { skip = false; set(text); if pop { thump += 1 }; return }
            set(String(chars[..<i]))
            var wait = chars[i - 1] == "\n" ? speed * 4 : speed
            while wait > 0 && !skip { try await pause(min(15, wait)); wait -= 15 }
        }
    }

    private func waitImage(_ url: URL?, upTo ms: Int) async throws {
        guard let url else { return }
        var left = ms
        while images[url] == nil, !failed.contains(url), left > 0 { try await pause(30); left -= 30 }
        if images[url] == nil, !failed.contains(url), let image = await ImageCache.shared.load(url) { images[url] = image }
    }

    private func push(_ kind: PhotoChatItem.Kind, _ text: String = "", time: String? = nil, url: URL? = nil, loading: Bool = false) {
        nextID += 1
        let item = PhotoChatItem(id: nextID, kind: kind, text: text, time: time, url: url, loading: loading)
        withAnimation(motion(.easeOut(duration: 0.45))) {
            typingDots = false
            items.append(item)
        }
    }

    /// `presentation.time` 의 시:분에서 시작해 말풍선마다 1분씩 흐른다(시안과 같다).
    private func nextTime() -> String? {
        guard var c = clock else { return nil }
        let text = "\(c.hour):" + String(format: "%02d", c.minute)
        c.minute += 1
        if c.minute >= 60 { c.minute = 0; c.hour += 1 }
        clock = c
        return text
    }

    #if DEBUG
    /// 시뮬레이터 확인용: 배너와 답장을 사람 대신 누른다.
    private func autoplayLoop() async throws {
        while !done {
            try await pause(200)
            if banner != nil && !bannerTapped { try await pause(3000); tapBanner() }
            if choices != nil && picked == nil && chosen == nil { try await pause(3000); choose(0) }
            if let id = peekID, !avatarTapped { try await pause(3000); tapAvatar(id) }
            if profileClosable && !profileTapped { try await pause(2500); tapProfile() }
        }
    }
    #endif
}

// MARK: - Colors

private enum PC {
    static let pink = AppTheme.romancePink
    static let pinkSoft = AppTheme.romancePinkSoft
    static let pinkBorder = Color(red: 1.0, green: 0.816, blue: 0.871) // #FFD0DE
    static let pinkInk = Color(red: 0.478, green: 0.141, blue: 0.271) // #7A2445
    static let pinkLabel = AppTheme.romancePinkDark // #E83870
    static let blue = AppTheme.accentBlue
    static let ink = AppTheme.primaryText
    static let muted = AppTheme.secondaryText
    static let line = AppTheme.border
    static let chatBG = AppTheme.background
    static let rowBG = AppTheme.mutedFill
    static let bannerBG = Color(red: 0.961, green: 0.961, blue: 0.969) // #F5F5F7
    static let timeInk = Color(red: 0.294, green: 0.325, blue: 0.365) // #4B535D
}

/// 사진을 `cover` 로 채우되 세로 18% 지점을 맞춘다(얼굴이 잘리지 않게). CSS object-position 50% 18%.
private extension VerticalAlignment {
    enum PhotoFocus: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height * 0.18 } }
    static let photoFocus = VerticalAlignment(PhotoFocus.self)
    /// 펼친 프로필 사진은 세로 15% 기준(CSS object-position 50% 15%).
    enum ProfileFocus: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height * 0.15 } }
    static let profileFocus = VerticalAlignment(ProfileFocus.self)
}

private struct FocusedPhoto: View {
    let image: UIImage?
    var focus: VerticalAlignment = .photoFocus
    var body: some View {
        Color.clear
            .overlay(alignment: Alignment(horizontal: .center, vertical: focus)) {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .clipped()
    }
}

private struct Avatar: View {
    let url: URL?
    let size: CGFloat
    var body: some View {
        CachedAsyncImage(url: url) { image in
            Color.clear.overlay(alignment: Alignment(horizontal: .center, vertical: .photoFocus)) { image.resizable().scaledToFill() }
        } placeholder: { Color(white: 0.85) }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// 프롤로그·채팅 없는 편·사진 없는 장면의 어두운 바탕(아래쪽에 자주빛 번짐).
private struct DarkBackdrop: View {
    var body: some View {
        EllipticalGradient(stops: [
            .init(color: Color(red: 0.227, green: 0.102, blue: 0.165), location: 0),     // #3a1a2a
            .init(color: Color(red: 0.078, green: 0.082, blue: 0.102), location: 0.55),  // #14151a
            .init(color: Color(red: 0.059, green: 0.067, blue: 0.082), location: 1),     // #0f1115
        ], center: UnitPoint(x: 0.5, y: 1.1), startRadiusFraction: 0, endRadiusFraction: 0.85)
        .ignoresSafeArea()
    }
}

// MARK: - 1. 프롤로그

private struct PrologueLayer: View {
    let runner: PhotoChatRunner
    let characterName: String
    let avatar: URL?
    let canStart: Bool
    let started: Bool
    let onSkip: () -> Void
    let onBack: () -> Void
    @State private var scale: CGFloat = 1
    @State private var fade: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            DarkBackdrop()

            Text(runner.prologueText)
                .font(.app(18.5, weight: .semibold))
                .tracking(-0.4)
                .lineSpacing(12)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .frame(minHeight: 72)
                .padding(.horizontal, 26)
                .scaleEffect(scale)
                .opacity(fade)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { runner.tap() }
                .accessibilityAddTraits(.isButton)

            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                }
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityLabel(Text("뒤로가기"))
                .accessibilityIdentifier("stage-intro-back")
                Spacer()
                Button(action: onSkip) {
                    Text("건너뛰기").font(.app(11)).foregroundStyle(.white.opacity(0.6))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 1))
                        .frame(minHeight: 44)
                }
                .disabled(!canStart || started)
                .opacity(canStart ? 1 : 0.4)
                .accessibilityIdentifier("stage-intro-skip")
            }
            .padding(.horizontal, 8)

            if let banner = runner.banner {
                NotificationBanner(text: banner, name: characterName, avatar: avatar) { runner.tapBanner() }
                    .padding(.top, 96)
                    .padding(.horizontal, 10)
                    .transition(.offset(y: -220).combined(with: .opacity))
            }
        }
        .onChange(of: runner.thump) { _, _ in
            guard !reduceMotion else { return }
            scale = 0.94; fade = 0.4
            withAnimation(.timingCurve(0.2, 0.9, 0.3, 1.3, duration: 0.35)) { scale = 1; fade = 1 }
        }
    }
}

private struct NotificationBanner: View {
    let text: String
    let name: String
    let avatar: URL?
    let onTap: () -> Void
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Avatar(url: avatar, size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(name).font(.app(14.5, weight: .bold)).foregroundStyle(PC.ink)
                        Spacer(minLength: 8)
                        HStack(spacing: 0) { Text(verbatim: "PING · "); Text("지금") }.font(.app(11)).foregroundStyle(PC.muted)
                    }
                    Text(text).font(.app(14.5)).foregroundStyle(PC.ink).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .padding(14)
            .background(PC.bannerBG, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(PC.pink.opacity(glow ? 1 : 0.33), lineWidth: glow ? 3 : 2)
                    .padding(-1.5)
            )
            .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
            .shadow(color: PC.pink.opacity(glow ? 0.65 : 0.2), radius: glow ? 15 : 5)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("stage-intro-banner")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true).delay(0.9)) { glow = true }
        }
    }
}

// MARK: - 2. 채팅

private struct ChatLayer: View {
    let runner: PhotoChatRunner
    let characterName: String
    let avatar: URL?
    let canStart: Bool
    let started: Bool
    let onSkip: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Color.clear
                .overlay(alignment: .bottom) {
                    // 넘치면 아래 기준으로 쌓이고 위는 잘린다(스크롤 없이 최신이 보이게).
                    VStack(spacing: 7) {
                        ForEach(runner.items) { item in
                            row(item).transition(.opacity.combined(with: .offset(y: 8)))
                        }
                        if runner.typingDots {
                            HStack { TypingBubble(); Spacer() }.padding(.leading, 37).transition(.opacity)
                        }
                        if runner.peekHint {
                            Text("\(characterName)의 프로필 사진을 눌러 보세요")
                                .font(.app(11.5, weight: .semibold)).foregroundStyle(PC.pinkInk)
                                .padding(.horizontal, 12).padding(.vertical, 4)
                                .background(PC.pinkSoft, in: Capsule())
                                .overlay(Capsule().stroke(PC.pinkBorder, lineWidth: 1))
                                .padding(.top, 4)
                                .transition(.opacity.combined(with: .offset(y: 8)))
                                .accessibilityIdentifier("stage-intro-profile-hint")
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .clipped()
                .opacity(runner.choices == nil ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.3), value: runner.choices == nil)
                .contentShape(Rectangle())
                .onTapGesture { runner.tap() }
            bottom
        }
        .background(PC.chatBG.ignoresSafeArea())
        .foregroundStyle(PC.ink)
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(spacing: 9) {
            Button(action: onBack) {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 44)
            }
            .foregroundStyle(PC.ink)
            .accessibilityLabel(Text("뒤로가기"))
            .accessibilityIdentifier("stage-intro-back")
            Avatar(url: avatar, size: 30).overlay(Circle().stroke(PC.line, lineWidth: 1))
            Text(characterName).font(.app(14, weight: .bold))
            Spacer()
            // 프롤로그의 건너뛰기와 같은 길(통화 시작). 통화할 수 없는 단계면 막는다.
            Button(action: onSkip) {
                Text("건너뛰기").font(.app(12, weight: .semibold)).foregroundStyle(PC.muted)
                    .padding(.horizontal, 11).padding(.vertical, 5)
                    .background(Color.white, in: Capsule())
                    .overlay(Capsule().stroke(PC.line, lineWidth: 1))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .disabled(!canStart || started)
            .opacity(canStart ? 1 : 0.4)
            .accessibilityIdentifier("stage-intro-skip")
        }
        .padding(.horizontal, 10)
        .frame(height: 54)
        .background(Color.white.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(PC.line).frame(height: 1) }
    }

    @ViewBuilder private var bottom: some View {
        if let choices = runner.choices {
            ReplySheet(runner: runner, choices: choices, name: characterName, avatar: avatar, title: runner.choiceTitle)
                .transition(.move(edge: .bottom))
        } else {
            Text("메시지 입력").font(.app(11.5)).foregroundStyle(Color(red: 0.627, green: 0.655, blue: 0.690))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 13).padding(.vertical, 9)
                .background(PC.rowBG, in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 10)
                .background(Color.white.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(PC.line).frame(height: 1) }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func row(_ item: PhotoChatItem) -> some View {
        switch item.kind {
        case .time:
            Text(item.text).font(.app(10.5)).foregroundStyle(PC.muted)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Color.white, in: Capsule()).overlay(Capsule().stroke(PC.line, lineWidth: 1))
                .frame(maxWidth: .infinity)
        case .her:
            HStack(alignment: .bottom, spacing: 7) {
                PeekAvatar(runner: runner, id: item.id, url: avatar, name: characterName)
                Text(item.text).font(.app(13.5)).lineSpacing(3)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.white, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 4, bottomTrailingRadius: 18, topTrailingRadius: 18))
                    .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 4, bottomTrailingRadius: 18, topTrailingRadius: 18).stroke(PC.line, lineWidth: 1))
                    .frame(maxWidth: 250, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                timeLabel(item.time)
                Spacer(minLength: 0)
            }
        case .me:
            HStack(alignment: .bottom, spacing: 5) {
                Spacer(minLength: 40)
                timeLabel(item.time)
                Text(item.text).font(.app(13.5)).lineSpacing(3).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(PC.blue, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18))
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .think:
            HStack {
                Spacer(minLength: 40)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("속마음").font(.app(9.5, weight: .bold)).foregroundStyle(PC.pinkLabel).padding(.trailing, 4)
                    Text(item.text).font(.app(13.5)).lineSpacing(3.5).foregroundStyle(PC.pinkInk)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(PC.pinkSoft, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18))
                        .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18).stroke(PC.pinkBorder, lineWidth: 1))
                        .frame(maxWidth: 270, alignment: .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 2)
        case .photo:
            HStack(alignment: .bottom, spacing: 7) {
                PeekAvatar(runner: runner, id: item.id, url: avatar, name: characterName)
                PhotoMessage(runner: runner, item: item)
                timeLabel(item.time)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder private func timeLabel(_ time: String?) -> some View {
        if let time {
            Text(time).font(.app(9)).foregroundStyle(PC.timeInk)
                .padding(.horizontal, 4).padding(.vertical, 1)
                .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                .fixedSize()
        }
    }
}

/// 그녀 말풍선 옆 프로필 원형(30). 프로필 훔쳐보기 차례면 분홍 테두리로 맥박치고, 누르면 흰 원이 퍼진다.
private struct PeekAvatar: View {
    let runner: PhotoChatRunner
    let id: Int
    let url: URL?
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let peek = runner.peekID == id
        // box-shadow 0 0 0 2px #fff, 0 0 0 4px #FF578A → 50% 지점 7px #FF578A55 · scale 1.08, 1.1s 반복.
        TimelineView(.animation(paused: !peek || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate / 1.1
            let k = peek && !reduceMotion ? (1 - cos((t - t.rounded(.down)) * 2 * .pi)) / 2 : 0
            Avatar(url: url, size: 30)
                .overlay(Circle().stroke(PC.line, lineWidth: 1))
                .background {
                    if peek {
                        ZStack {
                            Circle().fill(PC.pink.opacity(1 - k * 0.667)).padding(-(4 + 3 * k))
                            Circle().fill(Color.white).padding(-2)
                        }
                    }
                }
                .scaleEffect(1 + 0.08 * k)
        }
        .overlay { if runner.rippleID == id { TapRipple() } }
        .zIndex(peek ? 1 : 0)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { runner.avatarFrames[id] = $0 }
        .contentShape(Circle().inset(by: -8))
        .highPriorityGesture(TapGesture().onEnded { runner.tapAvatar(id) }, including: peek ? .all : .subviews)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(!peek)
        .accessibilityLabel(Text("\(name)의 프로필 사진"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { runner.tapAvatar(id) }
        .accessibilityIdentifier("stage-intro-profile-avatar")
    }
}

/// 누른 자리에 흰 반투명 원(46)이 0.45s 동안 1.5배로 퍼지며 사라진다.
private struct TapRipple: View {
    @State private var on = false
    var body: some View {
        Circle().fill(Color.white.opacity(0.7))
            .frame(width: 46, height: 46)
            .scaleEffect(on ? 1.5 : 0.3)
            .opacity(on ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.45)) { on = true } }
    }
}

private struct PhotoMessage: View {
    let runner: PhotoChatRunner
    let item: PhotoChatItem
    var body: some View {
        let image = item.url.flatMap { runner.images[$0] }
        FocusedPhoto(image: image)
            .background(Color(white: 0.88))
            .blur(radius: item.loading ? 12 : 0)
            .scaleEffect(item.loading ? 1.1 : 1)
            .frame(width: 168, height: 210)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PC.line, lineWidth: 1))
            .overlay { if item.loading { Spinner() } }
            .opacity(runner.expandingURL == item.url && runner.expandingURL != nil ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { runner.photoFrame = $0 }
            .accessibilityHidden(true)
    }
}

private struct Spinner: View {
    var body: some View {
        TimelineView(.animation) { context in
            let turns = context.date.timeIntervalSinceReferenceDate / 0.8
            ZStack {
                Circle().stroke(.white.opacity(0.4), lineWidth: 3)
                Circle().trim(from: 0, to: 0.25).stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees((turns - turns.rounded(.down)) * 360))
            }
            .frame(width: 34, height: 34)
        }
    }
}

private struct TypingBubble: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Color(red: 0.604, green: 0.631, blue: 0.663)).frame(width: 5, height: 5)
                        .opacity(reduceMotion ? 1 : blink(t - Double(i) * 0.15))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(PC.line, lineWidth: 1))
        }
        .accessibilityHidden(true)
    }
    private func blink(_ t: Double) -> Double {
        let p = t - t.rounded(.down) // 1초 주기, 가운데에서 0.25
        return 1 - 0.75 * (1 - abs(p - 0.5) * 2)
    }
}

private struct ReplySheet: View {
    let runner: PhotoChatRunner
    let choices: [StageIntroChoice]
    let name: String
    let avatar: URL?
    /// 채팅 없는 편: 패널 text 를 머리말로 쓴다(그녀에게 보내는 답장이 아니라 이름을 쓰지 않는다).
    var title: String? = nil
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            Capsule().fill(Color(red: 0.875, green: 0.890, blue: 0.910)).frame(width: 36, height: 4).padding(.bottom, 2)
            HStack(spacing: 8) {
                if let title {
                    Text(verbatim: title).font(.app(13, weight: .bold))
                } else {
                    Avatar(url: avatar, size: 24)
                    Text(LocaleStore.text("{name}에게 보낼 말").replacingOccurrences(of: "{name}", with: "\(name)")).font(.app(13, weight: .bold))
                }
                Spacer()
            }
            .foregroundStyle(PC.ink)
            .padding(.horizontal, 2)
            ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                Button { runner.choose(index) } label: { EmptyView() }
                    .buttonStyle(ReplyRowStyle(text: choice.text, index: index, chosen: runner.chosen == index,
                                               dimmed: runner.chosen != nil && runner.chosen != index))
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 8)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.4).delay(0.12 + Double(index) * 0.09), value: shown)
                    .accessibilityLabel(Text(verbatim: choice.text))
                    .accessibilityIdentifier("stage-intro-choice-\(index)")
            }
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 16)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 22)
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.96, blue: 0.95), Color(red: 0.97, green: 0.94, blue: 1)], startPoint: .top, endPoint: .bottom))
                .shadow(color: PC.ink.opacity(0.12), radius: 13, y: -8)
                .ignoresSafeArea(edges: .bottom)
        )
        .onAppear { shown = true }
    }
}

private struct ReplyRowStyle: ButtonStyle {
    let text: String
    let index: Int
    let chosen: Bool
    let dimmed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        let active = chosen || configuration.isPressed
        let soft = choicesColor
        HStack(spacing: 11) {
            Text(chosen ? "✦" : "✧")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(chosen ? Color.white : Color(red: 0.82, green: 0.36, blue: 0.58))
            Text(verbatim: text).font(.app(14)).lineSpacing(3).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Text("보내기").font(.app(11.5, weight: .bold)).foregroundStyle(chosen ? Color.white : Color(red: 0.75, green: 0.31, blue: 0.51))
                .opacity(active ? 1 : 0)
        }
        .foregroundStyle(chosen ? Color.white : Color(red: 0.29, green: 0.16, blue: 0.30))
        .padding(.vertical, 12).padding(.leading, 13).padding(.trailing, 12)
        .background(chosen ? LinearGradient(colors: [Color(red: 1, green: 0.44, blue: 0.56), Color(red: 0.71, green: 0.40, blue: 0.85)], startPoint: .leading, endPoint: .trailing) : soft,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
        .scaleEffect(chosen ? 1.04 : 1)
        .opacity(dimmed ? 0.35 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.62), value: chosen)
        .contentShape(Rectangle())
    }
    private var choicesColor: LinearGradient {
        let colors: [Color] = index.isMultiple(of: 2)
            ? [Color(red: 1, green: 0.89, blue: 0.85), Color(red: 0.98, green: 0.84, blue: 0.94)]
            : [Color(red: 0.93, green: 0.88, blue: 1), Color(red: 1, green: 0.89, blue: 0.94)]
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }
}

// MARK: - 3. 펼치기

/// 말풍선 속 사진이 그 자리에서 화면 전체로 커진다(모서리 16 → 0).
private struct ExpandingPhoto: View {
    let runner: PhotoChatRunner
    var body: some View {
        GeometryReader { proxy in
            if let url = runner.expandingURL, let image = runner.images[url] {
                let origin = proxy.frame(in: .global).origin
                let start = runner.photoFrame.offsetBy(dx: -origin.x, dy: -origin.y)
                let rect = runner.expanded ? CGRect(origin: .zero, size: proxy.size) : start
                FocusedPhoto(image: image)
                    .frame(width: rect.width, height: rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: runner.expanded ? 0 : 16, style: .continuous))
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 프로필 원형 자리에서 화면 전체로 커지는 그녀의 프로필 사진(원 → 모서리 0). 다 커지면 ✕·이름·상태.
/// 덮개가 떠 있는 동안 화면 어디를 눌러도(✕ 포함) runner.tapProfile — 닫을지는 runner 가 정한다.
private struct ProfilePeek: View {
    let runner: PhotoChatRunner
    let characterName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let url = runner.profileURL {
                GeometryReader { proxy in
                    let origin = proxy.frame(in: .global).origin
                    let start = runner.profileFrame.offsetBy(dx: -origin.x, dy: -origin.y)
                    let fade = reduceMotion || start.width == 0
                    let open = runner.profileExpanded || fade
                    let rect = open ? CGRect(origin: .zero, size: proxy.size) : start
                    ZStack {
                        Color(red: 0.106, green: 0.106, blue: 0.122) // #1b1b1f
                        FocusedPhoto(image: runner.images[url], focus: .profileFocus)
                    }
                    .frame(width: rect.width, height: rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: open ? 0 : rect.width / 2))
                    .position(x: rect.midX, y: rect.midY)
                    .opacity(fade ? (runner.profileExpanded ? 1 : 0) : 1)
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)

                details.opacity(runner.profileDetails ? 1 : 0)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { runner.tapProfile() }
        .allowsHitTesting(runner.profileURL != nil)
        .environment(\.colorScheme, .dark)
    }

    private var details: some View {
        VStack(spacing: 0) {
            HStack {
                Button { runner.tapProfile() } label: {
                    Text(verbatim: "✕").font(.system(size: 18)).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.black.opacity(0.4)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("닫기"))
                .accessibilityIdentifier("stage-intro-profile-close")
                Spacer()
            }
            .padding(.top, 10).padding(.leading, 10)
            Spacer()
            VStack(spacing: 6) {
                Text(verbatim: runner.profileInfo?.name ?? characterName).font(.app(20, weight: .semibold)).foregroundStyle(.white)
                if let status = runner.profileInfo?.status {
                    Text(verbatim: status).font(.app(14)).foregroundStyle(Color(white: 0.867)).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 48)
            .background(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.8), location: 0.5),
                                       .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
            )
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - 4·5. 장면

private struct SceneBackdrop: View {
    let runner: PhotoChatRunner
    var body: some View {
        ZStack {
            if let url = runner.sceneURL {
                // 사진에는 어둡게 깔기·흐리기 등 아무 효과도 넣지 않는다.
                FocusedPhoto(image: runner.images[url]).id(url).transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct SceneLayer: View {
    let runner: PhotoChatRunner
    let canStart: Bool
    let isCleared: Bool
    let started: Bool
    let onStart: () -> Void
    let onBack: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .bottom) {
                    Color.clear.frame(height: 84)
                    if !runner.subtitle.isEmpty {
                        Subtitle(text: runner.subtitleQuoted ? "“\(runner.subtitle)”" : runner.subtitle, large: runner.subtitleLarge)
                            .opacity(runner.subtitleVisible ? 1 : 0)
                    }
                }
                .padding(.horizontal, 22)
                if runner.showAccept {
                    // 대사 자막은 버튼 윗변에서 약 30 위 — 버튼이 그녀 몸 한가운데 떠 있지 않게 화면 맨 아래에 둔다.
                    accept
                        .padding(.top, 30)
                        .padding(.horizontal, 16)
                        .transition(.offset(y: 120).combined(with: .opacity))
                }
            }
            .padding(.bottom, runner.showAccept ? 22 : 30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { runner.tap() }

            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                }
                .foregroundStyle(.white)
                .accessibilityLabel(Text("뒤로가기"))
                .accessibilityIdentifier("stage-intro-back")
                Spacer()
                // 건너뛰기는 어느 화면에서나 상단에 있다(프롤로그·채팅과 같은 길). 사진 위라 흐린 바탕을 깐다.
                Button(action: onStart) {
                    Text("건너뛰기").font(.app(11)).foregroundStyle(.white.opacity(0.8))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color(red: 0.05, green: 0.05, blue: 0.06).opacity(0.25)))
                        .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 1))
                        .frame(minHeight: 44)
                }
                .disabled(!canStart || started)
                .opacity(canStart ? 1 : 0.4)
                .accessibilityIdentifier("stage-intro-skip")
            }
            .padding(.horizontal, 8)
        }
    }

    @ViewBuilder private var accept: some View {
        if canStart {
            StartTalkingButton(disabled: started, action: onStart)
        } else {
            // 통화 불가(잠김·클리어)면 버튼 자리에 안내 문구.
            Text(isCleared ? "클리어한 이야기예요" : "아직 잠긴 이야기예요")
                .font(.app(14, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
                .accessibilityIdentifier("stage-intro-call")
        }
    }
}

private struct Subtitle: View {
    let text: String
    let large: Bool
    var body: some View {
        Text(verbatim: text)
            .font(.app(large ? 17 : 15.5, weight: large ? .bold : .semibold))
            .tracking(-0.2)
            .lineSpacing(large ? 6 : 8)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background {
                // 글자 뒤에만 작은 반투명 바탕 — 사진을 크게 가리지 않는다.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(red: 0.047, green: 0.051, blue: 0.063).opacity(0.35)))
                    .environment(\.colorScheme, .dark)
            }
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 마지막 장면의 분홍 알약 버튼. 누르면 지금의 통화 시작(onStart)과 같다.
private struct StartTalkingButton: View {
    let disabled: Bool
    let action: () -> Void
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "play.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .offset(x: 1)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.white.opacity(0.25)))
                Text("대화 시작하기").font(.app(15, weight: .bold)).foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Capsule().fill(PC.pink))
            .shadow(color: PC.pink.opacity(breathe ? 0.55 : 0.3), radius: breathe ? 18 : 10, y: 6)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityIdentifier("stage-intro-call")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}
