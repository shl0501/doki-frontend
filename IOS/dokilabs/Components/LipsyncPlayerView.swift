import AVFoundation
import SwiftUI

/// 립싱크 세그먼트 링을 트는 화면.
///
/// `RemoteVideoPlayerView` 를 쓰지 않는 이유가 있다. 그쪽은 `AVPlayerLooper` 로 반복하는데,
/// Looper 는 **유한한 자산**을 복사해 큐에 채우는 도구다. 우리 재생목록은 끝이 없는
/// 라이브 HLS 라 템플릿이 될 수 없고, 물리면 재생이 아예 시작되지 않는다.
///
/// 라이브 HLS 는 스스로 계속 이어지므로 반복 장치가 필요 없다. 그냥 틀어 두면 된다 —
/// `LipsyncServer` 가 재생목록을 계속 늘려 주고, 어느 조각을 줄지(입 다뭄/움직임)는
/// 가져가는 순간에 정해진다.
struct LipsyncPlayerView: UIViewRepresentable {
    let playlistURL: URL
    /// 지금 재생 위치(초). 링이 첫 프레임으로 돌아오는 순간을 밖에서 잡으려고 흘려 준다.
    var onTime: ((TimeInterval) -> Void)?
    /// 행동 클립이 화면을 차지하는 동안 링을 세워 둔다.
    ///
    /// 교체는 링이 **첫 프레임**에 있을 때 일어난다. 그 자리에서 세워 두면 돌아올 때도
    /// 같은 프레임이라 이음새가 없다. 계속 돌게 두면 돌아오는 순간 자세가 튄다.
    var isPaused: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill

    func makeUIView(context: Context) -> LipsyncPlayerContainerView {
        let v = LipsyncPlayerContainerView(playlistURL: playlistURL, videoGravity: videoGravity)
        v.onTime = onTime
        return v
    }

    func updateUIView(_ uiView: LipsyncPlayerContainerView, context: Context) {
        uiView.setVideoGravity(videoGravity)
        uiView.onTime = onTime
        uiView.setPaused(isPaused)
    }
}

final class LipsyncPlayerContainerView: UIView {
    var onTime: ((TimeInterval) -> Void)?
    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()

    init(playlistURL: URL, videoGravity: AVLayerVideoGravity) {
        super.init(frame: .zero)
        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        // 영상만 있는 링이다. 소리는 WebRTC 로 따로 온다.
        player.isMuted = true
        let item = AVPlayerItem(url: playlistURL)
        // 앞서 받아 두는 양을 묶는다.
        //
        // 재생목록이 VOD 라 그냥 두면 플레이어가 한참 앞까지 받아 버린다. 갈래(입 다뭄/
        // 움직임)는 **가져가는 순간** 정해지므로, 멀리 받아 둘수록 그만큼 옛날 판단이
        // 화면에 나온다. 조각이 다 로컬 메모리에 있으니 짧게 잡아도 끊기지 않는다.
        item.preferredForwardBufferDuration = 1
        player.replaceCurrentItem(with: item)
        player.play()
        watch()
    }

    /// 플레이어가 실제로 그리고 있는지 1초마다 보고한다. 진단용.
    private var ticker: Timer?

    private func watch() {
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let item = player.currentItem else { return }
            onTime?(item.currentTime().seconds)
            let reason: String
            switch player.timeControlStatus {
            case .paused: reason = "멈춤"
            case .waitingToPlayAtSpecifiedRate: reason = "대기(\(player.reasonForWaitingToPlay?.rawValue ?? "?"))"
            case .playing: reason = "재생"
            @unknown default: reason = "?"
            }
            let err = item.error.map { " 오류=\($0.localizedDescription)" } ?? ""
            let log = item.errorLog()?.events.last.map { " 로그=\($0.errorComment ?? "")" } ?? ""
            AppTrace.send(
                "플레이어 \(reason) t=\(String(format: "%.1f", item.currentTime().seconds))"
                + " 상태=\(item.status.rawValue) 버퍼=\(item.isPlaybackLikelyToKeepUp)\(err)\(log)"
            )
        }
    }

    deinit { ticker?.invalidate() }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
        if !paused, player.rate == 0 { player.play() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, !paused, player.rate == 0 { player.play() }
    }

    func setVideoGravity(_ gravity: AVLayerVideoGravity) {
        playerLayer.videoGravity = gravity
    }

    private var paused = false

    func setPaused(_ on: Bool) {
        guard on != paused else { return }
        paused = on
        if on { player.pause() } else { player.play() }
    }
}
