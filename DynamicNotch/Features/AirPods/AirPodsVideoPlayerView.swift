// AirPodsVideoPlayerView.swift
// DynamicNotch / Features / AirPods
//
// Renders Apple's official AirPods transparent HEVC video loops directly
// inside the Dynamic Notch using AVPlayerLayer with clear background.

import SwiftUI
import AVFoundation
import AppKit

struct AirPodsVideoPlayerView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PlayerContainerNSView {
        PlayerContainerNSView(url: url)
    }

    func updateNSView(_ nsView: PlayerContainerNSView, context: Context) {
        nsView.updateURLIfNeeded(url)
    }

    static func dismantleNSView(_ nsView: PlayerContainerNSView, coordinator: ()) {
        nsView.tearDownPlayer()
    }
}

final class PlayerContainerNSView: NSView {
    private var player: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private var currentURL: URL?
    private var loadTask: Task<Void, Never>?
    private var loadGeneration: UInt64 = 0
    private var hasAttachedToWindow: Bool = false

    init(url: URL) {
        self.currentURL = url
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupPlayer(with: url)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateURLIfNeeded(_ url: URL) {
        guard currentURL != url || (player == nil && loadTask == nil) else { return }
        setupPlayer(with: url)
    }

    func tearDownPlayer() {
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil

        playerLooper?.disableLooping()
        playerLooper = nil

        player?.pause()
        player?.removeAllItems()
        player = nil

        playerLayer?.player = nil
        playerLayer?.removeFromSuperlayer()
        playerLayer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            hasAttachedToWindow = true
            if player == nil && loadTask == nil, let url = currentURL {
                setupPlayer(with: url)
            }
        } else if hasAttachedToWindow {
            hasAttachedToWindow = false
            tearDownPlayer()
        }
    }

    private func setupPlayer(with url: URL) {
        tearDownPlayer()
        self.currentURL = url
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        loadGeneration &+= 1
        let generation = loadGeneration

        loadTask = Task { @MainActor [weak self] in
            let asset = AVURLAsset(url: url)
            let isPlayable = (try? await asset.load(.isPlayable)) ?? true
            _ = try? await asset.load(.tracks)
            guard !Task.isCancelled, isPlayable else {
                if let self, self.loadGeneration == generation {
                    self.loadTask = nil
                }
                return
            }
            guard let self, self.loadGeneration == generation, !Task.isCancelled else { return }

            let playerItem = AVPlayerItem(asset: asset)
            let queuePlayer = AVQueuePlayer()
            queuePlayer.isMuted = true
            queuePlayer.volume = 0

            // Loop seamlessly using Apple's AVPlayerLooper
            let looper = AVPlayerLooper(player: queuePlayer, templateItem: playerItem)

            let videoLayer = AVPlayerLayer(player: queuePlayer)
            videoLayer.videoGravity = .resizeAspect
            videoLayer.backgroundColor = NSColor.clear.cgColor
            videoLayer.frame = self.bounds
            self.layer?.addSublayer(videoLayer)

            self.player = queuePlayer
            self.playerLooper = looper
            self.playerLayer = videoLayer
            self.loadTask = nil

            queuePlayer.play()
        }
    }

    func replay() {
        player?.seek(to: .zero)
        player?.play()
    }

    override func layout() {
        super.layout()
        playerLayer?.frame = bounds
    }

    deinit {
        loadTask?.cancel()
        playerLooper?.disableLooping()
        playerLooper = nil
        player?.pause()
        player?.removeAllItems()
        player = nil
        playerLayer?.player = nil
        playerLayer?.removeFromSuperlayer()
        playerLayer = nil
    }
}
