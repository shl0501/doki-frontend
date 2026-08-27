import AVKit
import SwiftUI

/// 번들 영상을 한 번만 재생하고 끝나면 알려 준다.
/// 결과 영상처럼 '다 보고 나서 다음이 있는' 연출에 쓴다.
struct OneShotVideoPlayerView: UIViewRepresentable {
    let resourceName: String
    /// 서버에서 받은 영상. 있으면 이걸 틀고, 없으면 번들의 resourceName 으로 떨어진다.
    /// 결과 영상처럼 캐릭터·단계마다 달라지는 자리는 서버가 주는 값이 정본이다.
    var remoteURL: URL? = nil
    var fileExtension: String = "mp4"
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    var onFinished: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> OneShotPlayerContainerView {
        let view = OneShotPlayerContainerView(
            resourceName: resourceName,
            remoteURL: remoteURL,
            fileExtension: fileExtension,
            isMuted: isMuted,
            videoGravity: videoGravity
        )
        view.onFinished = { context.coordinator.onFinished?() }
        return view
    }

    func updateUIView(_ uiView: OneShotPlayerContainerView, context: Context) {
        context.coordinator.onFinished = onFinished
        uiView.setMuted(isMuted)
    }

    final class Coordinator {
        var onFinished: (() -> Void)?
    }
}

final class OneShotPlayerContainerView: UIView {
    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private var endObserver: NSObjectProtocol?
    private var started = false
    var onFinished: (() -> Void)?

    init(
        resourceName: String,
        remoteURL: URL?,
        fileExtension: String,
        isMuted: Bool,
        videoGravity: AVLayerVideoGravity
    ) {
        super.init(frame: .zero)
        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        player.isMuted = isMuted
        // 서버가 준 영상이 정본이다. 아직 안 올린 캐릭터·단계도 있으므로 없으면
        // 번들에 넣어 둔 기본 영상으로 떨어진다 — 결과 화면이 비면 안 된다.
        if let url = remoteURL
            ?? Bundle.main.url(forResource: resourceName, withExtension: fileExtension) {
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let item = notification.object as? AVPlayerItem,
                  item === self.player.currentItem else { return }
            self.onFinished?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
        // 파일이 없으면 currentItem이 nil이라 재생을 시도하지 않는다.
        if !started, player.currentItem != nil, bounds.width > 0 {
            started = true
            player.play()
        }
    }

    func setMuted(_ isMuted: Bool) { player.isMuted = isMuted }
}
