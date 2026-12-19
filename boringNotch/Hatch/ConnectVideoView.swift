//
//  ConnectVideoView.swift
//  Hatch
//
//  Optional: play your own clip in the connect card instead of the 3D
//  model. Drop a square video with a black background at
//  ~/.hatch/earbuds.mp4 and Hatch plays it once, muted, each time
//  earbuds connect. The clip is not part of the repo.
//

import AVFoundation
import AppKit
import SwiftUI

enum ConnectVideo {
    /// ~/.hatch/earbuds.mp4 in the real home folder (the sandbox may read ~/.hatch/).
    static var url: URL? {
        guard let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir else { return nil }
        let url = URL(fileURLWithPath: String(cString: home)).appendingPathComponent(".hatch/earbuds.mp4")
        return FileManager.default.isReadableFile(atPath: url.path) ? url : nil
    }
}

struct ConnectVideoView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PlayerView {
        let view = PlayerView()
        let player = AVPlayer(url: url)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.actionAtItemEnd = .pause   // hold the last frame, no loop
        view.playerLayer.player = player
        player.play()
        return view
    }

    func updateNSView(_ nsView: PlayerView, context: Context) {}

    static func dismantleNSView(_ nsView: PlayerView, coordinator: ()) {
        nsView.playerLayer.player?.pause()
        nsView.playerLayer.player = nil
    }

    final class PlayerView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            playerLayer.videoGravity = .resizeAspect
            playerLayer.backgroundColor = NSColor.black.cgColor
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            CATransaction.commit()
        }
    }
}
