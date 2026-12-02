// MediaObserver+Controls.swift
// DynamicNotch / Observers

import Foundation
import AppKit

extension MediaObserver {

    // MARK: - 6. Playback Transport Controls

    @MainActor
    func togglePlayPause() {
        if var track = currentTrack {
            track.isPlaying.toggle()
            track.timestamp = Date()
            setCurrentTrack(track)
        }
        sendTransportCommand("playpause", mediaRemoteCmd: 2, mediaKey: 16)
    }

    @MainActor
    func nextTrack() {
        sendTransportCommand("next track", mediaRemoteCmd: 4, mediaKey: 17)
    }

    @MainActor
    func previousTrack() {
        sendTransportCommand("previous track", mediaRemoteCmd: 5, mediaKey: 18)
    }

    @MainActor
    func toggleFavorite(for track: NowPlayingInfo? = nil) {
        let current = track ?? currentTrack

        // Tactile feedback
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)

        guard let targetTrack = current else { return }

        let targetApp = targetTrack.appName.isEmpty == false ? targetTrack.appName : getLastActiveApp()
        let isSpotify = targetApp.localizedCaseInsensitiveContains("spotify") ||
                        (targetApp.isEmpty && SpotifyAPIService.shared.isSpotifyRunning) ||
                        (targetTrack.trackID?.contains("spotify") == true)

        if isSpotify {
            Task {
                await SpotifyAPIService.shared.toggleFavorite(track: targetTrack)
            }
        } else if targetApp.localizedCaseInsensitiveContains("music") {
            let isNowFavorited = MediaFavoritesManager.shared.toggleFavorite(for: targetTrack)
            NowPlayingViewModel.shared.isFavorited = isNowFavorited
            toggleAppleMusicFavorite()
        } else {
            let isNowFavorited = MediaFavoritesManager.shared.toggleFavorite(for: targetTrack)
            NowPlayingViewModel.shared.isFavorited = isNowFavorited
        }
    }

    func toggleAppleMusicFavorite() {
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            let script = """
            tell application id "com.apple.Music"
                try
                    set favorited of current track to not (favorited of current track)
                end try
            end tell
            """
            _ = self?.runAppleScript(script)
        }
    }

    @MainActor
    func seek(to time: TimeInterval) {
        let targetTime = max(0, time)
        let targetApp = currentTrack?.appName.isEmpty == false ? currentTrack!.appName : getLastActiveApp()

        // 1. Optimistic UI update
        if var track = currentTrack {
            track.elapsedTime = targetTime
            track.timestamp = Date()
            assignCurrentTrack(track)
            NowPlayingViewModel.shared.liveElapsedTime = targetTime
        }

        // 2. Spotify
        if targetApp == "Spotify" {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                _ = self?.runAppleScript("tell application id \"com.spotify.client\" to set player position to \(targetTime)")
            }
            return
        }

        // 3. Apple Music
        if targetApp == "Music" {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                _ = self?.runAppleScript("tell application id \"com.apple.Music\" to set player position to \(targetTime)")
            }
            return
        }

        // 4. Safari (YouTube / Web video)
        if targetApp.localizedCaseInsensitiveContains("Safari") || targetApp.localizedCaseInsensitiveContains("YouTube") {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                let script = """
                tell application "Safari"
                    if (count of windows) > 0 then
                        repeat with w in windows
                            repeat with t in tabs of w
                                set tURL to URL of t
                                if tURL contains "youtube.com/watch" or tURL contains "youtu.be/" then
                                    try
                                        do JavaScript "const v = document.querySelector('video'); if (v) v.currentTime = \(targetTime);" in t
                                    end try
                                    return
                                end if
                            end repeat
                        end repeat
                    end if
                end tell
                """
                _ = self?.runAppleScript(script)
            }
        }

        // 5. Chromium browsers (Chrome, Arc, Brave, Edge) with YouTube tabs
        if targetApp.contains("Chrome") || targetApp.contains("Arc") || targetApp.contains("Brave") || targetApp.contains("Edge") {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                let script = """
                tell application "\(targetApp)"
                    if (count of windows) > 0 then
                        repeat with w in windows
                            repeat with t in tabs of w
                                if URL of t contains "youtube.com/watch" or URL of t contains "youtu.be/" then
                                    execute t javascript "const v = document.querySelector('video'); if (v) v.currentTime = \(targetTime);"
                                    return
                                end if
                            end repeat
                        end repeat
                    end if
                end tell
                """
                _ = self?.runAppleScript(script)
            }
        }

        // 6. MediaRemote Command 11 (kMRChangePlaybackPosition) for native system players (QuickTime, Podcasts, etc.)
        if let mrSendCommand = self.mrSendCommand {
            let options: [String: Any] = [
                "kMRMediaRemoteOptionPlaybackPosition": NSNumber(value: targetTime)
            ]
            _ = mrSendCommand(11, options)
        }
    }

    func sendTransportCommand(_ appleScriptCmd: String, mediaRemoteCmd: UInt32, mediaKey: Int32) {
        let current = snapshotCurrentTrack()
        let targetApp = (current?.appName.isEmpty == false ? current?.appName : nil) ?? getLastActiveApp()
        let isSpotify = (targetApp == "Spotify")
        let isMusic = (targetApp == "Music")
        let hasSpotify = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
        let hasMusic = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty

        if isSpotify && hasSpotify {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                _ = self?.runAppleScript("tell application id \"com.spotify.client\" to \(appleScriptCmd)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self?.syncActivePlayerPositionIfNeeded()
                }
            }
        } else if isMusic && hasMusic {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                _ = self?.runAppleScript("tell application id \"com.apple.Music\" to \(appleScriptCmd)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self?.syncActivePlayerPositionIfNeeded()
                }
            }
        } else {
            var sent = false
            if let mrSendCommand = self.mrSendCommand {
                sent = mrSendCommand(mediaRemoteCmd, nil)
            }
            if !sent {
                postSystemMediaKey(mediaKey)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.queryMediaRemote(isInitial: false)
            }
        }
    }

    func postSystemMediaKey(_ key: Int32) {
        func sendKey(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((key << 16) | (down ? 0xa00 : 0xb00))
            guard let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { return }
            ev.cgEvent?.post(tap: .cghidEventTap)
        }
        sendKey(down: true)
        sendKey(down: false)
    }

    func runAppleScript(_ source: String) -> String? {
        let result = AppleScriptExecutor.execute(source)
        guard result.errorMessage == nil else { return nil }
        return result.stringValue
    }

    // MARK: - App Activation / Redirection

    @MainActor
    func openActiveMediaApp(for track: NowPlayingInfo? = nil) {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)

        let target = track ?? currentTrack
        let appName = target?.appName.trimmingCharacters(in: .whitespacesAndNewlines) ?? getLastActiveApp()
        let lowerName = appName.lowercased()

        // 1. Spotify (check bundle ID and name)
        if lowerName.contains("spotify") || (lowerName.isEmpty && SpotifyAPIService.shared.isSpotifyRunning) {
            activateApp(bundleIdentifier: "com.spotify.client", fallbackNames: ["Spotify"])
            return
        }

        // 2. Apple Music (Handles multilingual: "Music", "Müzik", "Musique", etc.)
        if lowerName.contains("music") || lowerName.contains("müzik") || lowerName.contains("musique") || lowerName.contains("apple music") {
            activateApp(bundleIdentifier: "com.apple.Music", fallbackNames: ["Music", "Müzik", "Musique", "Apple Music"])
            return
        }

        // 3. YouTube detection: If app or artist is YouTube, find the running browser playing media
        if isBrowserMediaTrack(target) || lowerName.contains("youtube") {
            for browserBundle in Self.browserBundleIDs {
                if let app = NSRunningApplication.runningApplications(withBundleIdentifier: browserBundle).first {
                    activateRunningApp(app)
                    return
                }
            }
        }

        // 4. Known Media Players & Browsers
        let playerMappings: [(identifier: String, names: [String])] = [
            ("com.google.Chrome", ["chrome", "google chrome"]),
            ("com.apple.Safari", ["safari"]),
            ("company.thebrowser.Browser", ["arc"]),
            ("com.brave.Browser", ["brave", "brave browser"]),
            ("com.microsoft.edgemac", ["edge", "microsoft edge"]),
            ("org.mozilla.firefox", ["firefox"]),
            ("com.operasoftware.Opera", ["opera"]),
            ("com.apple.podcasts", ["podcast", "podcasts"]),
            ("com.apple.tv", ["tv", "apple tv"]),
            ("org.videolan.vlc", ["vlc"]),
            ("com.colliderli.iina", ["iina"]),
            ("com.apple.QuickTimePlayerX", ["quicktime", "quicktime player"]),
            ("com.tidal.desktop", ["tidal"]),
            ("com.deezer.deezer-desktop", ["deezer"]),
            ("com.amazon.music", ["amazon music"])
        ]

        for mapping in playerMappings {
            if mapping.names.contains(where: { lowerName.contains($0) }) {
                activateApp(bundleIdentifier: mapping.identifier, fallbackNames: mapping.names)
                return
            }
        }

        // 5. General Running Application Search (fuzzy matching)
        if !appName.isEmpty {
            let runningApps = NSWorkspace.shared.runningApplications
            if let matchedApp = runningApps.first(where: { app in
                if let loc = app.localizedName, loc.localizedCaseInsensitiveContains(appName) || appName.localizedCaseInsensitiveContains(loc) {
                    return true
                }
                if let bid = app.bundleIdentifier, bid.localizedCaseInsensitiveContains(appName) {
                    return true
                }
                return false
            }) {
                activateRunningApp(matchedApp)
                return
            }
        }

        // 6. Intelligent Fallback: Check which major player is actually running
        if SpotifyAPIService.shared.isSpotifyRunning {
            activateApp(bundleIdentifier: "com.spotify.client", fallbackNames: ["Spotify"])
        } else if !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty {
            activateApp(bundleIdentifier: "com.apple.Music", fallbackNames: ["Music", "Müzik"])
        }
    }

    func activateApp(bundleIdentifier: String, fallbackNames: [String]) {
        // Method 1: Find existing running application by bundle identifier
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first {
            activateRunningApp(app)
            return
        }

        // Method 2: Launch or activate via NSWorkspace OpenConfiguration (non-blocking)
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: nil)
            return
        }

        // Method 3: Serialized async AppleScript activation fallback
        AppleScriptExecutor.executeAsync("tell application id \"\(bundleIdentifier)\" to activate")

        // Method 4: Match among running applications by fallback names
        for name in fallbackNames {
            if let app = NSWorkspace.shared.runningApplications.first(where: {
                $0.localizedName?.localizedCaseInsensitiveCompare(name) == .orderedSame ||
                $0.localizedName?.localizedCaseInsensitiveContains(name) == true
            }) {
                activateRunningApp(app)
                return
            }
        }
    }

    func activateRunningApp(_ app: NSRunningApplication) {
        if app.isHidden {
            app.unhide()
        }
        if #available(macOS 14.0, *) {
            app.activate()
        } else {
            app.activate(options: .activateAllWindows)
        }

        // Additional AppleScript raise guarantee for stubborn background panels
        if let bid = app.bundleIdentifier, !bid.isEmpty {
            AppleScriptExecutor.executeAsync("tell application id \"\(bid)\" to activate")
        }
    }
}
