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
    let onConnected: () -> Void
    let onCancel: () -> Void

    /// 더 빨리 받았어도 이만큼은 머문다. 즉시 넘어가면 연결됐다는 감각이 없다.
    private static let minimumWait: TimeInterval = 2.5
    /// 여기까지는 기다리고, 못 받았으면 사진으로 시작한다.
    private static let maximumWait: TimeInterval = 6.0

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
        await prepareMedia()
        ticker.cancel()
        onConnected()
    }

    /// "연결 중..." 점 애니메이션. 준비가 끝나면 취소된다.
    private func animateDots() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            dots = (dots + 1) % 4
        }
    }

    /// 첫 영상을 받는다. 최소 대기는 반드시 채우고, 최대 대기를 넘기면 못 받았어도 넘어간다.
    private func prepareMedia() async {
        let started = Date()

        guard let cid = Int(character.id) else {
            await holdRemaining(from: started)
            return
        }

        // 사진 먼저 — 배경이 비어 있는 시간을 없앤다.
        do {
            photoURL = try await CharacterProfileAPI.fetch(characterID: cid).photoURL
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

        if let clips {
            // 발화 영상과 나머지 대기 영상은 붙잡지 않는다 — 필요해지는 건 한참 뒤다.
            let background = clips.speaking.compactMap(\.videoURL)
                + Array(clips.idleURLs(mood: "good").dropFirst())
            CallMediaCache.shared.prefetch(background)

            // 기다리는 건 이 한 편뿐이다.
            if let first = clips.idleURLs(mood: "good").first {
                await waitForCache(first, until: started.addingTimeInterval(Self.maximumWait))
            }
        }

        await holdRemaining(from: started)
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
