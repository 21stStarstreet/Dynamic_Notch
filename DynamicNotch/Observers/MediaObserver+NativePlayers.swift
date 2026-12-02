// MediaObserver+NativePlayers.swift
// DynamicNotch / Observers

import Foundation
import AppKit
import Combine

extension MediaObserver {

    // MARK: - 3. Distributed Notifications for Spotify & Apple Music (Fast Push)

    func registerDistributedNotifications() {
        guard !isDistributedNotificationsRegistered else { return }
        isDistributedNotificationsRegistered = true
        let dnc = DistributedNotificationCenter.default()

        dnc.addObserver(
            self,
            selector: #selector(handleSpotifyNotification(_:)),
            name: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )

        dnc.addObserver(
            self,
            selector: #selector(handleAppleMusicNotification(_:)),
            name: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )

        dnc.addObserver(
            self,
            selector: #selector(handleAppleMusicNotification(_:)),
            name: NSNotification.Name("com.apple.iTunes.playerInfo"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc func handleSpotifyNotification(_ notification: Notification) {
        guard isLifecycleActive(), let info = notification.userInfo else { return }
        setLastActiveApp("Spotify")

        let state = info["Player State"] as? String ?? "Paused"
        let isPlaying = (state.lowercased() == "playing")

        let title  = info["Name"] as? String ?? ""
        let artist = info["Artist"] as? String ?? ""
        let album  = info["Album"] as? String ?? ""

        if title.isEmpty {
            if var current = snapshotCurrentTrack(), current.appName == "Spotify", current.isPlaying {
                current.isPlaying = false
                current.timestamp = Date()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.setCurrentTrack(current)
                    }
                }
            }
            return
        }

        let rawDuration = (info["Duration"] as? NSNumber)?.doubleValue ?? 0
        let duration = rawDuration > 1000 ? rawDuration / 1000.0 : rawDuration
        let elapsed  = (info["Playback Position"] as? NSNumber)?.doubleValue ?? 0

        let cacheKey = "Spotify-\(title)-\(artist)-\(album)"
        let cachedArt = cachedArtwork(for: cacheKey)
        let trackID = info["Track ID"] as? String

        var track = NowPlayingInfo(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsedTime: elapsed,
            artwork: cachedArt,
            isPlaying: isPlaying,
            appName: "Spotify",
            trackID: trackID
        )
        let isFav = MediaFavoritesManager.shared.isFavorited(track: track)
        track.isFavorited = isFav

        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let trackID, SpotifyAPIService.shared.isConnected {
                    track.isFavorited = isFav || SpotifyAPIService.shared.isLiked(spotifyURI: trackID)
                }
                self.setCurrentTrack(track)
            }
        }

        if cachedArt == nil {
            fetchSpotifyArtwork(for: cacheKey)
        }
    }

    @objc func handleAppleMusicNotification(_ notification: Notification) {
        guard isLifecycleActive(), let info = notification.userInfo else { return }
        setLastActiveApp("Music")

        let state = info["Player State"] as? String ?? "Paused"
        let isPlaying = (state.lowercased() == "playing")

        let title  = info["Name"] as? String ?? ""
        let artist = info["Artist"] as? String ?? ""
        let album  = info["Album"] as? String ?? ""

        if title.isEmpty {
            if var current = snapshotCurrentTrack(), current.appName == "Music", current.isPlaying {
                current.isPlaying = false
                current.timestamp = Date()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.setCurrentTrack(current)
                    }
                }
            }
            return
        }

        let totalTimeMS = (info["Total Time"] as? NSNumber)?.doubleValue ?? 0
        let duration = totalTimeMS > 0 ? totalTimeMS / 1000.0 : 0
        let elapsed  = (info["Elapsed Time"] as? NSNumber)?.doubleValue ?? 0

        let cacheKey = "Music-\(title)-\(artist)-\(album)"
        let cachedArt = cachedArtwork(for: cacheKey)

        var track = NowPlayingInfo(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsedTime: elapsed,
            artwork: cachedArt,
            isPlaying: isPlaying,
            appName: "Music"
        )
        track.isFavorited = MediaFavoritesManager.shared.isFavorited(track: track)

        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.setCurrentTrack(track)
            }
        }

        if cachedArt == nil {
            fetchAppleMusicArtwork(for: cacheKey)
        }
    }

    // MARK: - 3b. Fast Seek & Loop Synchronizer for Music.app & Spotify

    func syncActivePlayerPositionIfNeeded() {
        guard let current = snapshotCurrentTrack(), current.isPlaying else { return }

        if current.appName == "Music" {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty else { return }
            guard beginPositionSync() else { return }
            mediaWorkerQueue.async { [weak self] in
                guard let self else { return }
                defer { self.endPositionSync() }
                let script = """
                tell application id "com.apple.Music"
                    try
                        return (player state as text) & "|||" & (player position as text)
                    on error
                        return ""
                    end try
                end tell
                """
                guard let output = self.runAppleScript(script), !output.isEmpty else { return }
                let parts = output.components(separatedBy: "|||")
                guard parts.count >= 2 else { return }
                let stateText = parts[0].lowercased()
                let isPlayingNow = stateText.contains("play") || stateText.contains("kpsp")
                guard let pos = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else { return }

                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard var track = self.currentTrack, track.appName == "Music" else { return }
                        let currentLive = track.currentLiveElapsed
                        let diff = abs(currentLive - pos)
                        let isLooped = (track.isPlaying && currentLive > 5.0 && pos < 3.0)
                        let playStateChanged = (track.isPlaying != isPlayingNow)

                        if playStateChanged || diff > 1.5 || isLooped || (!track.isPlaying && isPlayingNow) {
                            track.isPlaying = isPlayingNow
                            track.elapsedTime = pos
                            track.timestamp = Date()
                            self.setCurrentTrack(track)
                        }
                    }
                }
            }
        } else if current.appName == "Spotify" {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty else { return }
            guard beginPositionSync() else { return }
            mediaWorkerQueue.async { [weak self] in
                guard let self else { return }
                defer { self.endPositionSync() }
                let script = """
                tell application id "com.spotify.client"
                    try
                        return (player state as text) & "|||" & (player position as text)
                    on error
                        return ""
                    end try
                end tell
                """
                guard let output = self.runAppleScript(script), !output.isEmpty else { return }
                let parts = output.components(separatedBy: "|||")
                guard parts.count >= 2 else { return }
                let stateText = parts[0].lowercased()
                let isPlayingNow = stateText.contains("play") || stateText.contains("kpsp")
                guard let pos = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else { return }

                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard var track = self.currentTrack, track.appName == "Spotify" else { return }
                        let currentLive = track.currentLiveElapsed
                        let diff = abs(currentLive - pos)
                        let isLooped = (track.isPlaying && currentLive > 5.0 && pos < 3.0)
                        let playStateChanged = (track.isPlaying != isPlayingNow)

                        if playStateChanged || diff > 1.5 || isLooped || (!track.isPlaying && isPlayingNow) {
                            track.isPlaying = isPlayingNow
                            track.elapsedTime = pos
                            track.timestamp = Date()
                            self.setCurrentTrack(track)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 4. Workspace & Display Sleep Observers

    func registerWorkspaceTerminationObserver() {
        guard !isWorkspaceObserversRegistered else { return }
        isWorkspaceObserversRegistered = true
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            self,
            selector: #selector(handleAppTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceAppLaunched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(handleScreensDidSleep(_:)),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(handleScreensDidWake(_:)),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
    }

    @objc func handleWorkspaceAppLaunched(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let bid = app.bundleIdentifier,
              Self.browserBundleIDs.contains(bid) else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.updateSyncTimerState()
            }
        }
    }

    @objc func handleScreensDidSleep(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isScreenAsleep = true
                self.updateSyncTimerState()
            }
        }
    }

    @objc func handleScreensDidWake(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isScreenAsleep = false
                if self.isLifecycleActive() {
                    self.queryMediaRemote(isInitial: false)
                }
                self.updateSyncTimerState()
            }
        }
    }

    @objc func handleAppTerminated(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }

        // If the application that was currently playing terminates, collapse immediately
        if let current = snapshotCurrentTrack() {
            let matchesDirectApp = (current.appName == app.localizedName || current.appName == app.bundleIdentifier)
            let isTerminatedAppBrowser = isBrowserApp(app.localizedName ?? "", bundleID: app.bundleIdentifier)
            let isCurrentTrackBrowser = isBrowserMediaTrack(current)

            if matchesDirectApp || (isTerminatedAppBrowser && isCurrentTrackBrowser) {
                cancelPauseTimeout()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.setCurrentTrack(nil)
                    }
                }
                return
            }
        }

        if let bid = app.bundleIdentifier, Self.browserBundleIDs.contains(bid) {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.updateSyncTimerState()
                }
            }
        }
    }

    func updatePauseTimeout(isPlaying: Bool) {
        pauseTimeoutWorkItem?.cancel()
        pauseTimeoutWorkItem = nil

        if !isPlaying {
            // Retain paused media across ALL players (Spotify, Music, Browsers) for 5 minutes (300 seconds).
            let duration: TimeInterval = pausedRetentionDuration

            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.currentTrack?.isPlaying == false {
                        self.setCurrentTrack(nil)
                    }
                }
            }
            pauseTimeoutWorkItem = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + duration,
                execute: work
            )
        }
    }

    func cancelPauseTimeout() {
        pauseTimeoutWorkItem?.cancel()
        pauseTimeoutWorkItem = nil
    }

}
