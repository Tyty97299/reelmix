import SwiftUI
import AVFoundation
import UIKit

/// A muted looping video preview for the Editor.
struct LoopingPlayerView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.configure(url: url)
        context.coordinator.currentURL = url
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {
        if context.coordinator.currentURL != url {
            context.coordinator.currentURL = url
            uiView.configure(url: url)
        }
    }

    static func dismantleUIView(_ uiView: PlayerView, coordinator: Coordinator) {
        uiView.stop()
    }

    final class Coordinator {
        var currentURL: URL?
    }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        private var player: AVPlayer?
        private var loopObserver: NSObjectProtocol?

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            playerLayer.videoGravity = .resizeAspect
            playerLayer.backgroundColor = UIColor.black.cgColor
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
        }

        func configure(url: URL) {
            stop()
            let item = AVPlayerItem(url: url)
            let newPlayer = AVPlayer(playerItem: item)
            newPlayer.isMuted = true
            newPlayer.actionAtItemEnd = .none
            playerLayer.player = newPlayer
            player = newPlayer
            loopObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                self?.player?.seek(to: .zero)
                self?.player?.play()
            }
            newPlayer.play()
        }

        func stop() {
            if let loopObserver {
                NotificationCenter.default.removeObserver(loopObserver)
                self.loopObserver = nil
            }
            player?.pause()
            player = nil
            playerLayer.player = nil
        }

        deinit {
            if let loopObserver { NotificationCenter.default.removeObserver(loopObserver) }
        }
    }
}
