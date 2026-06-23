import AVKit
import SwiftUI

struct LoopingVideoPlayerView: UIViewRepresentable {
    let resourceName: String
    var fileExtension: String = "mp4"
    var isPlaying: Bool = true
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill

    func makeUIView(context: Context) -> PlayerContainerView {
        PlayerContainerView(
            resourceName: resourceName,
            fileExtension: fileExtension,
            isPlaying: isPlaying,
            isMuted: isMuted,
            videoGravity: videoGravity
        )
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.setMuted(isMuted)
        uiView.setPlaying(isPlaying)
        uiView.setVideoGravity(videoGravity)
    }
}

final class PlayerContainerView: UIView {
    private var playerLooper: AVPlayerLooper?
    private let player: AVQueuePlayer
    private let playerLayer = AVPlayerLayer()

    init(
        resourceName: String,
        fileExtension: String,
        isPlaying: Bool,
        isMuted: Bool,
        videoGravity: AVLayerVideoGravity
    ) {
        let url = Bundle.main.url(forResource: resourceName, withExtension: fileExtension)
        let item = url.map { AVPlayerItem(url: $0) }
        player = AVQueuePlayer()
        super.init(frame: .zero)

        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        if let item {
            playerLooper = AVPlayerLooper(player: player, templateItem: item)
            player.isMuted = isMuted
            if isPlaying {
                player.play()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    func setPlaying(_ isPlaying: Bool) {
        if isPlaying {
            player.play()
        } else {
            player.pause()
        }
    }

    func setMuted(_ isMuted: Bool) {
        player.isMuted = isMuted
    }

    func setVideoGravity(_ gravity: AVLayerVideoGravity) {
        playerLayer.videoGravity = gravity
    }
}
