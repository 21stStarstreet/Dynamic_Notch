// NowPlayingViewModel.swift
// DynamicNotch / Features / NowPlaying
//
// Manages local interpolated playback time, synchronized lyrics engine,
// and artwork accent color extraction for NowPlayingView.

import SwiftUI
import Combine

extension Notification.Name {
    static let notchLyricsToggleRequested = Notification.Name("notchLyricsToggleRequested")
    static let notchAudioRouteToggleRequested = Notification.Name("notchAudioRouteToggleRequested")
    static let notchNowPlayingVolumeToggleRequested = Notification.Name("notchNowPlayingVolumeToggleRequested")
}

@MainActor
final class NowPlayingLyricsState: ObservableObject {
    @Published var currentLyrics: TrackLyrics? = nil
    @Published var isLoadingLyrics: Bool = false
    @Published var lyricsLoadFailed: Bool = false
    @Published var activeLyricIndex: Int? = nil
    @Published var isInPrelude: Bool = false
}

@MainActor
final class NowPlayingViewModel: ObservableObject {

    static let shared = NowPlayingViewModel()

    @Published var liveElapsedTime: TimeInterval = 0 {
        didSet {
            updateActiveLyricIndex(for: liveElapsedTime)
        }
    }
    @Published var accentColor: Color = .white
    @Published var isFavorited: Bool = false
    @Published var currentTrack: NowPlayingInfo? = nil

    // MARK: - Synchronized Lyrics & Audio Route State

    let lyricsState = NowPlayingLyricsState()
    @Published var isLyricsExpanded: Bool = false {
        didSet {
            if isLyricsExpanded {
                fetchLyricsIfNeeded()
            }
        }
    }
    @Published var isAudioRouteExpanded: Bool = false
    @Published var isVolumeExpanded: Bool = false

    private var tickTimer: AnyCancellable?
    private var lyricsFetchTask: Task<Void, Never>?

    private var lastSyncedTitle: String = ""
    private var lastSyncedArtist: String = ""
    private var lastFetchedLyricsKey: String = ""
    private var lastIsPlaying: Bool = false
    private var currentDuration: TimeInterval = 0

    func sync(with info: NowPlayingInfo) {
        currentTrack = info
        currentDuration = info.duration
        let isNewTrack = (info.title != lastSyncedTitle || info.artist != lastSyncedArtist)

        if isNewTrack {
            lastSyncedTitle = info.title
            lastSyncedArtist = info.artist
            liveElapsedTime = info.currentLiveElapsed
            isFavorited = MediaFavoritesManager.shared.isFavorited(track: info) || info.isFavorited

            lyricsFetchTask?.cancel()
            lyricsFetchTask = nil
            lyricsState.currentLyrics = nil
            lyricsState.activeLyricIndex = nil
            lyricsState.isInPrelude = false
            lyricsState.lyricsLoadFailed = false
            lyricsState.isLoadingLyrics = false
            lastFetchedLyricsKey = ""
            if isLyricsExpanded {
                fetchLyricsIfNeeded()
            }

            if info.appName.lowercased().contains("spotify") || SpotifyAPIService.shared.isSpotifyRunning {
                Task {
                    await SpotifyAPIService.shared.checkIfLiked(track: info)
                }
            }
        } else {
            // Keep local favorites and playback info consistently in sync
            let localFav = MediaFavoritesManager.shared.isFavorited(track: info)
            if localFav {
                if !isFavorited {
                    isFavorited = true
                }
            } else if info.isFavorited != isFavorited {
                isFavorited = info.isFavorited
            }
        }
        if info.isPlaying {
            // MediaRemote / system provides timestamp-corrected live elapsed.
            let serverElapsed = info.currentLiveElapsed
            let divergence = abs(serverElapsed - liveElapsedTime)

            // Detect seek forward/backward (> 2.0s divergence), loop-back to start, or resume after unmount
            let isLoopedBack = (liveElapsedTime > 5.0 && serverElapsed < 3.0)
            if divergence > 2.0 || isLoopedBack || tickTimer == nil {
                liveElapsedTime = serverElapsed
            }
        } else {
            // Paused: snap to the exact reported position.
            liveElapsedTime = info.elapsedTime
        }

        if accentColor != info.accentColor {
            accentColor = info.accentColor
        }

        // Only restart the tick timer when play/pause state actually changes,
        // on a new track, or if the timer died. Recreating every second would interrupt
        // the 1-second counter and cause subtle drift / reset issues.
        let playStateChanged = (info.isPlaying != lastIsPlaying)
        lastIsPlaying = info.isPlaying

        if isNewTrack || playStateChanged || (info.isPlaying && tickTimer == nil) {
            tickTimer?.cancel()
            tickTimer = nil

            if info.isPlaying {
                tickTimer = Timer.publish(every: 1.0, tolerance: 0.2, on: .main, in: .common)
                    .autoconnect()
                    .sink { [weak self] _ in
                        guard let self else { return }
                        let duration = self.currentDuration
                        if duration > 0 {
                            if self.liveElapsedTime < duration {
                                self.liveElapsedTime += 1.0
                            }
                        } else {
                            self.liveElapsedTime += 1.0
                        }
                    }
            }
        }
    }

    func pauseTickTimer() {
        tickTimer?.cancel()
        tickTimer = nil
    }

    func clearTrack() {
        tickTimer?.cancel()
        tickTimer = nil
        lyricsFetchTask?.cancel()
        lyricsFetchTask = nil

        currentTrack = nil
        lastIsPlaying = false
        lastSyncedTitle = ""
        lastSyncedArtist = ""
        lastFetchedLyricsKey = ""
        currentDuration = 0
        lyricsState.currentLyrics = nil
        lyricsState.activeLyricIndex = nil
        lyricsState.isInPrelude = false
        lyricsState.isLoadingLyrics = false
        lyricsState.lyricsLoadFailed = false
    }

    // MARK: - Lyrics & Audio Route Management

    func fetchLyricsIfNeeded() {
        guard isLyricsExpanded, let info = currentTrack, !info.title.isEmpty else { return }
        let key = "\(info.artist.lowercased())|\(info.title.lowercased())"
        if key != lastFetchedLyricsKey || (lyricsState.currentLyrics == nil && !lyricsState.isLoadingLyrics && !lyricsState.lyricsLoadFailed) {
            lastFetchedLyricsKey = key
            fetchLyrics(for: info)
        }
    }

    func toggleLyrics() {
        NotificationCenter.default.post(
            name: .notchLyricsToggleRequested,
            object: nil
        )
    }

    func toggleAudioRoute() {
        NotificationCenter.default.post(
            name: .notchAudioRouteToggleRequested,
            object: nil
        )
    }

    func toggleVolume() {
        NotificationCenter.default.post(
            name: .notchNowPlayingVolumeToggleRequested,
            object: nil
        )
    }

    private func fetchLyrics(for info: NowPlayingInfo) {
        lyricsFetchTask?.cancel()
        lyricsState.currentLyrics = nil
        lyricsState.activeLyricIndex = nil
        lyricsState.isInPrelude = false
        lyricsState.lyricsLoadFailed = false
        lyricsState.isLoadingLyrics = true

        let title = info.title
        let artist = info.artist
        let album = info.album
        let duration = info.duration

        lyricsFetchTask = Task { [weak self] in
            let lyrics = await LyricsService.shared.fetchLyrics(
                title: title,
                artist: artist,
                album: album,
                duration: duration
            )
            guard let self, !Task.isCancelled else { return }
            self.lyricsState.isLoadingLyrics = false
            if let lyrics, lyrics.hasLyrics {
                self.lyricsState.currentLyrics = lyrics
                self.lyricsState.lyricsLoadFailed = false
                self.updateActiveLyricIndex(for: self.liveElapsedTime)
            } else {
                self.lyricsState.currentLyrics = nil
                self.lyricsState.isInPrelude = false
                self.lyricsState.lyricsLoadFailed = true
            }
        }
    }

    func updateActiveLyricIndex(for time: TimeInterval) {
        guard let lyrics = lyricsState.currentLyrics, lyrics.isSynced, !lyrics.lines.isEmpty else {
            if lyricsState.activeLyricIndex != nil {
                lyricsState.activeLyricIndex = nil
            }
            if lyricsState.isInPrelude {
                lyricsState.isInPrelude = false
            }
            return
        }

        let inPrelude = lyrics.lines.first.map { time < $0.timestamp - 1.5 } ?? false
        if lyricsState.isInPrelude != inPrelude {
            lyricsState.isInPrelude = inPrelude
        }

        // Find the latest lyric line whose timestamp <= current time (+0.15s anticipation window)
        let idx = lyrics.lines.lastIndex(where: { $0.timestamp <= (time + 0.15) })
        if lyricsState.activeLyricIndex != idx {
            lyricsState.activeLyricIndex = idx
        }
    }

    deinit {
        tickTimer?.cancel()
        lyricsFetchTask?.cancel()
    }
}
