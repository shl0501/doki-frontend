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
    let voice: RtcVoiceSession?
    let onConnected: () -> Void
    let onCancel: () -> Void

    /// 더 빨리 받았어도 이만큼은 머문다. 즉시 넘어가면 연결됐다는 감각이 없다.
    private static let minimumWait: TimeInterval = 2.5
    /// 여기까지는 기다리고, 못 받았으면 사진으로 시작한다.
    ///
    /// 기다리는 대상이 첫 idle 한 편에서 인사·대기·말하기·행동 전부로 늘었으니
    /// 그만큼 늘려 잡는다. 그래도 상한은 둔다 — 여기서 무한정 기다리면 느린 망에서
    /// 앱이 통째로 멈춘 것처럼 보인다.
    private static let maximumWait: TimeInterval = 15.0
    /// 여자친구는 다른 단계의 대기 영상까지 받으므로 그만큼 길게 잡는다.
    /// 갈아입기가 매끄러운 대신 연결이 길어지는 쪽을 택한 것이다.
    private static let girlfriendWait: TimeInterval = 40.0

    @State private var photoURL: URL?
    @State private var pulse = false
    @State private var dots = 0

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

                Text(stage.name)
                    .font(.app(11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(.white.opacity(0.14), in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .padding(.top, 18)

                Spacer()

                cancelButton
                    .padding(.bottom, 56)
            }
        }
        .ignoresSafeArea()
        .task { await run() }
    }

    // MARK: - Pieces

    /// 프로필 사진을 크게 깔고 어둡게 덮는다. 통화 화면도 인물 영상으로 시작하므로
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
                .stroke(AppTheme.callGreen.opacity(0.5), lineWidth: 2)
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
        Button(action: onCancel) {
            Image(systemName: "xmark")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(AppTheme.hangUpRed, in: Circle())
                .shadow(color: .black.opacity(0.4), radius: 12, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("통화 취소")
    }

    // MARK: - Connect

    private func run() async {
        // 점 애니메이션은 곁다리다. 준비가 끝나면 세워야지, 이게 진행 시간을 정하면 안 된다.
        let ticker = Task { await animateDots() }
        // 회선과 영상을 **같이** 준비한다. 순서대로 하면 둘을 더한 만큼 기다린다.
        async let line: Void = openLine()
        async let media: Void = prepareMedia()
        _ = await line
        _ = await media
        ticker.cancel()
        onConnected()
    }

    /// 음성 회선을 **미리** 연다. 소리를 내보내는 게 아니라 받을 자리를 만드는 것이다.
    ///
    /// 통화에 들어가자마자 첫 마디를 요청하는데, 그 요청에 `ttsClientId` 가 실리려면
    /// 회선이 그때 이미 서 있어야 한다. 들어간 뒤에 열기 시작하면 그만큼 소리가 늦다.
    ///
    /// **첫 마디 자체는 여기서 받지 않는다.** 서버가 대사를 만드는 순간 음성도 같이
    /// 쏘는 구조라(server-voiced), 여기서 받으면 아직 연결 화면인데 소리가 먼저 난다.
    /// 말도 소리도 행동도 통화에 들어간 뒤에 시작해야 한다.
    private func openLine() async {
        guard let voice else { return }
        await voice.connect()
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
    private func prepareMedia() async {
        let started = Date()

        guard let cid = Int(character.id) else {
            await holdRemaining(from: started)
            return
        }

        // 사진 먼저 — 배경이 비어 있는 시간을 없앤다.
        //
        // 같은 응답에서 이 단계의 첫 대사 음성 주소도 챙긴다. 미리 합성해 둔
        // 소리라, 받아만 두면 통화가 열리는 순간 바로 틀 수 있다.
        var openingAudioURL: URL?
        do {
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            photoURL = detail.photoURL
            openingAudioURL = detail.stages
                .first { $0.index == stage.index }?
                .openingAudioURL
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
                .compactMap { URL(string: $0.url) }
        } catch {
            AppTrace.record(error, context: "특별 클립 cid=\(cid) stage=\(stage.index)")
        }

        var wanted: [URL] = []
        // 첫 대사 음성이 맨 앞이다. 통화가 열리자마자 필요하고, 영상보다 훨씬 작다
        // (60~90KB). 뒤에 두면 영상 몇 편을 기다리다 정작 첫 소리를 놓친다.
        if let openingAudioURL { wanted.append(openingAudioURL) }
        if let clips {
            // 순서가 곧 우선순위다. 앞의 것이 먼저 필요해진다.
            wanted += clips.greetingURLs
            wanted += clips.idleURLs(mood: "good")
            wanted += clips.speakingURLs
        }
        wanted += actionURLs
        // 여자친구는 통화 중에 단계를 갈아입는다. 그때 받기 시작하면 갈아입는 순간이
        // 통째로 비므로, 다른 단계의 대기 영상까지 미리 받아 둔다. 갈아입기가 없는
        // 사이에서는 이번 단계 것만 있으면 된다.
        if RelationshipStage.isGirlfriend(character.id) {
            wanted += await otherStageIdleURLs(cid: cid)
        }

        // 중복은 뺀다. `Set` 으로 접으면 순서가 사라져 인사보다 행동을 먼저 받는다.
        var seen = Set<URL>()
        let queue = wanted.filter { seen.insert($0).inserted }

        guard !queue.isEmpty else {
            await holdRemaining(from: started)
            return
        }

        // **한 편씩 받는다.** 한꺼번에 걸면 회선을 편수만큼 나눠 써서 마감까지 하나도
        // 못 끝낸다 — 실측으로 15초를 다 쓰고 5편 중 0편이었다. 순서대로 받으면 같은
        // 시간에 앞의 몇 편은 확실히 손에 들어오고, 그 앞쪽이 먼저 필요한 것들이다.
        let cap = RelationshipStage.isGirlfriend(character.id)
            ? Self.girlfriendWait
            : Self.maximumWait
        let deadline = started.addingTimeInterval(cap)
        for url in queue {
            if Date() >= deadline { break }
            if CallMediaCache.shared.isCached(url) { continue }
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                CallMediaCache.shared.fetchNow(url) { _ in cont.resume() }
            }
        }
        // 마감 안에 못 받은 것은 뒤에서 계속 받는다. 통화 화면이 배경 줄을 이어받는다.
        let leftover = queue.filter { !CallMediaCache.shared.isCached($0) }
        if !leftover.isEmpty { CallMediaCache.shared.prefetchOrdered(leftover) }
        let ready = queue.filter { CallMediaCache.shared.isCached($0) }.count
        AppTrace.send(String(
            format: "🎞 진입 전 영상 %d/%d편 %.1f초",
            ready, queue.count, Date().timeIntervalSince(started)
        ))

        await holdRemaining(from: started)
    }

    /// 이번 단계를 뺀 나머지 단계의 대기 영상.
    ///
    /// 여자친구만 쓴다. 단계 수만큼 카탈로그를 부르지만 클립 목록은 가벼운 조회라
    /// 병렬로 한 번에 받는다 — 순서대로 부르면 단계 수만큼 왕복이 쌓인다.
    private func otherStageIdleURLs(cid: Int) async -> [URL] {
        guard let detail = try? await CharacterProfileAPI.fetch(characterID: cid),
              let catalog = try? CallStageCatalog(validating: detail)
        else { return [] }
        let others = catalog.stages
            .filter(\.isUnlocked)
            .map(\.index)
            .filter { $0 != stage.index }
        guard !others.isEmpty else { return [] }

        return await withTaskGroup(of: [URL].self) { group in
            for index in others {
                group.addTask {
                    guard let set = try? await CallClipsAPI.fetch(
                        characterID: cid, stage: index
                    ) else { return [] }
                    // 서버가 그 단계 세트가 없으면 아래 단계로 내려 준다(ADR-0015).
                    // 그때는 이미 받는 중인 것과 같으므로 담지 않는다.
                    guard set.stage == index else { return [] }
                    return set.idleURLs(mood: "good")
                }
            }
            var collected: [URL] = []
            for await urls in group { collected += urls }
            return collected
        }
    }

    /// 캐시에 파일이 떨어질 때까지, 또는 마감까지 기다린다.
    private func waitForCache(_ url: URL, until deadline: Date) async {
        guard !CallMediaCache.shared.isCached(url) else { return }
        CallMediaCache.shared.prefetch([url])

        while Date() < deadline {
            if CallMediaCache.shared.isCached(url) { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    /// 최소 대기를 못 채웠으면 그만큼 더 머문다.
    private func holdRemaining(from started: Date) async {
        let remaining = Self.minimumWait - Date().timeIntervalSince(started)
        guard remaining > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
    }
}
