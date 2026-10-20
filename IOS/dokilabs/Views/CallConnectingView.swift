import SwiftUI

/// 통화 연결 화면. 실제 전화가 잠깐 울리는 그 구간을 흉내 내면서, 그 사이에 첫 영상을 받는다.
///
/// 다운로드 완료를 기다리지 않는다. idle 한 편이 캐릭터에 따라 24MB까지 가는데 느린 망에서는
/// 몇 분이 걸린다 — 화면을 네트워크에 묶으면 앱이 통째로 멈춘 것처럼 보인다. 그래서
/// 최소/최대 대기만 두고, 못 받았으면 프로필 사진으로 시작한 뒤 도착하는 대로 갈아끼운다.
///
/// 기다리는 대상은 idle 1편뿐이다. 발화 영상은 유저가 메시지를 쓰고 응답이 오기까지
/// 최소 15초가 남아 있어서, 여기서 붙잡을 이유가 없다(백그라운드로 계속 받는다).
struct CallConnectingView: View {
    let character: Character
    let stage: CallStage
    /// 이번 통화의 음성 회선. 첫 마디를 소리로 들으려면 요청보다 먼저 서 있어야 한다.
    let voice: CallVoiceSession?
    let onConnected: () -> Void
    let onCancel: () -> Void

    /// 더 빨리 받았어도 이만큼은 머문다. 즉시 넘어가면 연결됐다는 감각이 없다.
    private static let minimumWait: TimeInterval = 2.5
    /// 회선과 영상을 합쳐 여기까지만 기다린다. 못 받은 것은 통화 화면이 뒤에서 이어 받는다.
    ///
    /// 여자친구도 같은 10초다. 예전에는 다른 단계 대기 영상까지 여기서 받느라 40초를 잡았는데,
    /// 그만큼 고른 단계 영상이 늦게 받혔다. 이제 여기서는 **고른 단계 세트만** 받고, 다른
    /// 단계는 통화에 들어간 뒤 배경 줄이 그 뒤에 붙여 받는다.
    private static let maximumWait: TimeInterval = 10.0

    @State private var photoURL: URL?
    @State private var pulse = false
    @State private var dots = 0
    /// 통화로 넘어갔는지. 넘어가지 않고 사라지면(취소) 이 화면이 건 다운로드를 끊는다.
    @State private var handedOff = false
    /// 이 화면이 받으려던 영상과 그걸 한 편씩 받는 작업. 취소할 때 끊으려고 들고 있다.
    @State private var connectQueue: [URL] = []
    @State private var loader: Task<Void, Never>?

    var body: some View {
        ZStack {
            backdrop

            VStack(spacing: 0) {
                Spacer()

                avatar
                    .padding(.bottom, 26)

                Text(character.name)
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(.white)

                Text(statusLine)
                    .font(.app(14))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.top, 6)
                    .animation(nil, value: dots)   // 점만 바뀌는데 글자가 흔들리면 산만하다

                Spacer()

                cancelButton
                    .padding(.bottom, 56)
            }
        }
        .ignoresSafeArea()
        .task { await run() }
        .onDisappear { if !handedOff { stopMedia() } }
    }

    // MARK: - Pieces

    /// 고른 단계의 사진을 크게 깔고 어둡게 덮는다. 통화 화면도 인물 영상으로 시작하므로
    /// 두 화면이 같은 그림에서 이어지는 것처럼 보인다.
    private var backdrop: some View {
        ZStack {
            Color.black

            // scaledToFill 은 세로 사진을 화면보다 넓게 만든다. 잘라 두지 않으면 그 폭이
            // ZStack 전체 크기가 되고, 그 안에서 가운데 정렬된 내용이 오른쪽으로 밀린다.
            GeometryReader { geo in
                RemoteCharacterImage(character: character, url: photoURL)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            .blur(radius: 28)
            .opacity(0.5)

            LinearGradient(
                colors: [.black.opacity(0.55), .black.opacity(0.25), .black.opacity(0.8)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    /// 퍼져 나가는 링은 아바타 프레임 밖으로 나가야 하므로 ZStack 으로 따로 겹친다.
    /// `.background` 에 두면 아바타 크기에 갇혀 잘린 채로만 보인다.
    private var avatar: some View {
        ZStack {
            Circle()
                .stroke(AppTheme.romancePink.opacity(0.55), lineWidth: 2)
                .frame(width: 136, height: 136)
                .scaleEffect(pulse ? 1.6 : 1)
                .opacity(pulse ? 0 : 0.85)

            RemoteCharacterImage(character: character, url: photoURL, isCircle: true)
                .frame(width: 136, height: 136)
                .overlay { Circle().stroke(.white.opacity(0.28), lineWidth: 1) }
                .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
        }
        // 링이 퍼질 자리를 미리 비워 둔다. 안 그러면 레이아웃이 링 크기에 맞춰 흔들린다.
        .frame(width: 220, height: 220)
        .onAppear {
            withAnimation(.easeOut(duration: 1.7).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }

    private var statusLine: String {
        "연결 중" + String(repeating: ".", count: dots)
    }

    private var cancelButton: some View {
        Button(action: { stopMedia(); onCancel() }) {
            Image(systemName: "xmark")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(AppTheme.hangUpRed, in: Circle())
                .shadow(color: .black.opacity(0.4), radius: 12, y: 5)
        }
        .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))
        .accessibilityLabel("통화 취소")
    }

    // MARK: - Connect

    private func run() async {
        let started = Date()
        let deadline = started.addingTimeInterval(Self.maximumWait)
        // 점 애니메이션은 곁다리다. 준비가 끝나면 세워야지, 이게 진행 시간을 정하면 안 된다.
        let ticker = Task { await animateDots() }
        // 회선과 영상을 **같이** 준비한다. 순서대로 하면 둘을 더한 만큼 기다린다.
        // 둘 다 같은 마감(10초)까지만 기다린다 — 연결 화면 전체가 10초를 넘지 않는다.
        async let line: Void = openLine(until: deadline)
        async let media: Void = prepareMedia(started: started, deadline: deadline)
        _ = await line
        _ = await media
        ticker.cancel()
        // 취소로 화면이 내려갔으면 통화로 넘기지 않는다.
        guard !Task.isCancelled else { return }
        await holdRemaining(from: started)
        guard !Task.isCancelled else { return }
        handedOff = true
        onConnected()
    }

    /// 취소. 이 화면이 받던 영상(급한 한 편씩 받던 것과 스토리부터 이어 온 배경 줄)을 끊는다.
    private func stopMedia() {
        loader?.cancel()
        loader = nil
        CallMediaCache.shared.stopDraining()
        CallMediaCache.shared.cancel(connectQueue)
    }

    /// 음성 회선을 **미리** 연다. 소리를 내보내는 게 아니라 받을 자리를 만드는 것이다.
    ///
    /// 통화에 들어가자마자 첫 마디를 요청하는데, 그 요청에 `ttsClientId` 가 실리려면
    /// 회선이 그때 이미 서 있어야 한다. 들어간 뒤에 열기 시작하면 그만큼 소리가 늦다.
    ///
    /// **첫 마디 자체는 여기서 받지 않는다.** 서버가 대사를 만드는 순간 음성도 같이
    /// 쏘는 구조라(server-voiced), 여기서 받으면 아직 연결 화면인데 소리가 먼저 난다.
    /// 말도 소리도 행동도 통화에 들어간 뒤에 시작해야 한다.
    ///
    /// 마감까지만 기다린다. 못 열었으면 통화 화면이 다시 연다(`voice.connect()` 는 열리는
    /// 중이면 건너뛴다).
    private func openLine(until deadline: Date) async {
        guard let voice else { return }
        let done = Flag()
        let opening = Task { await voice.connect(); done.value = true }
        await wait(for: done, until: deadline)
        if Task.isCancelled { opening.cancel() }
    }
    /// "연결 중..." 점 애니메이션. 준비가 끝나면 취소된다.
    private func animateDots() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            dots = (dots + 1) % 4
        }
    }

    /// 이번 단계에서 **바로 쓰일 영상을 다 받고** 들어간다.
    ///
    /// 기다리는 대상은 넷이다. 인사(통화가 붙고 처음 트는 것), 대기(그 사이 내내 도는 것),
    /// 말하기(첫 대사에 입이 움직이는 것), 특별 행동(사용자가 눌러 바로 트는 것).
    /// 하나라도 없으면 그 자리에서 검은 화면이거나 버퍼링이 보인다.
    ///
    /// 감정 클립은 안 기다린다. 어느 것이 뽑힐지 서버가 턴마다 정하므로 미리 알 수 없다.
    ///
    /// **최대 대기는 지킨다.** idle 한 편이 24MB까지 가는데 느린 망에서는 몇 분이 걸린다 —
    /// 화면을 네트워크에 묶으면 앱이 통째로 멈춘 것처럼 보인다. 마감을 넘기면 못 받은
    /// 것은 스트리밍으로 틀고, 배경 다운로드는 계속된다.
    private func prepareMedia(started: Date, deadline: Date) async {
        guard let cid = Int(character.id) else { return }

        // 사진 먼저 — 배경이 비어 있는 시간을 없앤다.
        // 첫 마디 소리는 통화 스트림(`output_ready.audioUrl`)이 실어 오므로 여기서 받지 않는다.
        do {
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            // 고른 단계의 사진을 깐다. 프로필 사진은 단계와 무관해 다른 의상이 보이므로
            // 그 단계 사진이 없을 때만 쓴다 — 여기는 누구에게 거는지만 알아보면 되는 자리다.
            photoURL = detail.stagePhotoURL(stage: stage.index) ?? detail.photoURL
        } catch {
            AppTrace.record(error, context: "프로필 사진 cid=\(cid)")
        }

        // 이 단계의 클립 세트. 실패하면 이전 단계 영상이 그대로 돌아 '단계를 골랐는데
        // 옛날 영상이 나온다'로 보인다 — 조용히 삼키면 원인을 찾을 수가 없다.
        var clips: CallClips?
        do {
            clips = try await CallClipsAPI.fetch(characterID: cid, stage: stage.index)
            AppTrace.send("클립 세트 cid=\(cid) stage=\(stage.index)")
        } catch {
            AppTrace.record(error, context: "클립 세트 cid=\(cid) stage=\(stage.index)")
        }

        // 눌러서 바로 트는 행동 영상. 사용자가 언제 누를지 모르므로 미리 받아 둔다.
        var actionURLs: [URL] = []
        do {
            actionURLs = try await CallActionAPI.fetch(characterID: cid, stage: stage.index)
                .compactMap(\.videoURL)
        } catch {
            AppTrace.record(error, context: "특별 클립 cid=\(cid) stage=\(stage.index)")
        }
        guard !Task.isCancelled else { return }

        // **이번 통화에 고른 단계 세트만** 받는다. 여자친구도 마찬가지다 — 다른 단계 대기
        // 영상은 통화에 들어간 뒤 배경 줄이 이 뒤에 붙여 받는다(VideoCallView loadCallClips).
        var wanted: [URL] = []
        if let clips {
            // 순서가 곧 우선순위다. 앞의 것이 먼저 필요해진다.
            wanted += clips.greetingURLs
            wanted += clips.idleURLs(mood: "good")
            wanted += clips.speakingURLs
        }
        wanted += actionURLs

        // 중복은 뺀다. `Set` 으로 접으면 순서가 사라져 인사보다 행동을 먼저 받는다.
        var seen = Set<URL>()
        let queue = wanted.filter { seen.insert($0).inserted }
        connectQueue = queue
        guard !queue.isEmpty else { return }

        // **한 편씩 받는다.** 한꺼번에 걸면 회선을 편수만큼 나눠 써서 마감까지 하나도
        // 못 끝낸다 — 실측으로 15초를 다 쓰고 5편 중 0편이었다. 순서대로 받으면 같은
        // 시간에 앞의 몇 편은 확실히 손에 들어오고, 그 앞쪽이 먼저 필요한 것들이다.
        //
        // 받기는 따로 돌리고 **마감에서 끊고 나온다.** 한 편이 수십 MB 라, 편 사이에서만
        // 마감을 재면 마지막 한 편 때문에 연결 화면이 마감을 훌쩍 넘긴다.
        let done = Flag()
        let job = Task {
            for url in queue {
                if Task.isCancelled { break }
                if CallMediaCache.shared.isCached(url) { continue }
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    CallMediaCache.shared.fetchNow(url) { _ in cont.resume() }
                }
            }
            done.value = true
        }
        loader = job
        await wait(for: done, until: deadline)
        job.cancel()
        // 취소면 넘길 것도 없다 — 끊는 건 stopMedia 가 한다.
        guard !Task.isCancelled else { return }

        // 마감 안에 못 받은 것은 **배경 줄 앞에** 넘긴다. 통화 화면은 이 뒤에 나머지를 붙인다
        // (appendDraining) — 같은 파일을 두 줄이 따로 받지 않는다. 받는 중이던 한 편은 줄이
        // 그 완료를 기다렸다가 다음으로 간다.
        let leftover = queue.filter { !CallMediaCache.shared.isCached($0) }
        if !leftover.isEmpty { CallMediaCache.shared.appendDraining(leftover) }
        let ready = queue.count - leftover.count
        AppTrace.send(String(
            format: "🎞 진입 전 영상 %d/%d편 %.1f초",
            ready, queue.count, Date().timeIntervalSince(started)
        ))
    }

    /// 표시가 서거나, 마감이 되거나, 취소될 때까지 기다린다.
    private func wait(for flag: Flag, until deadline: Date) async {
        while !flag.value, !Task.isCancelled, Date() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    /// 최소 대기를 못 채웠으면 그만큼 더 머문다.
    private func holdRemaining(from started: Date) async {
        let remaining = Self.minimumWait - Date().timeIntervalSince(started)
        guard remaining > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
    }
}

/// 다른 작업이 끝났다고 알리는 표시. 연결 화면의 작업은 모두 메인 액터에서 돈다.
@MainActor
private final class Flag {
    var value = false
}
