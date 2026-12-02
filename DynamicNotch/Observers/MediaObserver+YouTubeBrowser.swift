// MediaObserver+YouTubeBrowser.swift
// DynamicNotch / Observers

import Foundation
import AppKit

extension MediaObserver {

    // MARK: - Browser YouTube Tab Verification

    func checkIfYouTubeTabExists() -> Bool {
        guard isYouTubeDetectionEnabled else { return false }
        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        )

        let supportedBrowserIDs: Set<String> = [
            "com.apple.Safari", "com.apple.SafariTechnologyPreview",
            "com.google.Chrome", "com.google.Chrome.canary", "com.google.Chrome.beta",
            "company.thebrowser.Browser",
            "com.brave.Browser", "com.brave.Browser.nightly",
            "com.microsoft.edgemac", "com.microsoft.edgemac.Canary"
        ]

        if runningBundleIDs.isDisjoint(with: supportedBrowserIDs) {
            return false
        }

        // 1. Safari
        if runningBundleIDs.contains("com.apple.Safari") || runningBundleIDs.contains("com.apple.SafariTechnologyPreview") {
            let safariApp = runningBundleIDs.contains("com.apple.SafariTechnologyPreview") ? "Safari Technology Preview" : "Safari"
            let script = """
            tell application "\(safariApp)"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts" or u contains "youtube.com/live" or u contains "music.youtube.com" then
                                return "true"
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return "false"
            """
            if let result = runAppleScript(script), result.contains("true") {
                return true
            }
        }

        // 2. Google Chrome
        if runningBundleIDs.contains("com.google.Chrome") || runningBundleIDs.contains("com.google.Chrome.canary") || runningBundleIDs.contains("com.google.Chrome.beta") {
            let chromeApp = runningBundleIDs.contains("com.google.Chrome.canary") ? "Google Chrome Canary" : "Google Chrome"
            let script = """
            tell application "\(chromeApp)"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts" or u contains "youtube.com/live" or u contains "music.youtube.com" then
                                return "true"
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return "false"
            """
            if let result = runAppleScript(script), result.contains("true") {
                return true
            }
        }

        // 3. Arc Browser
        if runningBundleIDs.contains("company.thebrowser.Browser") {
            let script = """
            tell application "Arc"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts" or u contains "youtube.com/live" or u contains "music.youtube.com" then
                                return "true"
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return "false"
            """
            if let result = runAppleScript(script), result.contains("true") {
                return true
            }
        }

        // 4. Brave Browser
        if runningBundleIDs.contains("com.brave.Browser") || runningBundleIDs.contains("com.brave.Browser.nightly") {
            let script = """
            tell application "Brave Browser"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts" or u contains "youtube.com/live" or u contains "music.youtube.com" then
                                return "true"
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return "false"
            """
            if let result = runAppleScript(script), result.contains("true") {
                return true
            }
        }

        // 5. Microsoft Edge
        if runningBundleIDs.contains("com.microsoft.edgemac") || runningBundleIDs.contains("com.microsoft.edgemac.Canary") {
            let script = """
            tell application "Microsoft Edge"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts" or u contains "youtube.com/live" or u contains "music.youtube.com" then
                                return "true"
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return "false"
            """
            if let result = runAppleScript(script), result.contains("true") {
                return true
            }
        }

        return false
    }

    // MARK: - Browser YouTube Tab Bridge (Safari, Chrome, Arc, Brave, Edge)

    func pollBrowserYouTubeState() -> Bool {
        guard isYouTubeDetectionEnabled else { return false }
        // Do not interrupt actively playing Spotify or Apple Music
        if let current = snapshotCurrentTrack(), current.isPlaying && current.appName != "YouTube" {
            return false
        }

        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        )

        var foundData: String? = nil

        // 1. Check Safari
        if runningBundleIDs.contains("com.apple.Safari") || runningBundleIDs.contains("com.apple.SafariTechnologyPreview") {
            let safariApp = runningBundleIDs.contains("com.apple.SafariTechnologyPreview") ? "Safari Technology Preview" : "Safari"
            let script = """
            tell application "\(safariApp)"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set tURL to URL of t
                            if tURL contains "youtube.com/watch" or tURL contains "youtu.be/" or tURL contains "youtube.com/shorts" or tURL contains "youtube.com/live" or tURL contains "music.youtube.com" then
                                set tName to name of t
                                set jsData to ""
                                try
                                    set jsData to (do JavaScript "const v = document.querySelector('video'); v ? (v.currentTime + '|||' + v.duration + '|||' + (v.paused ? 'PAUSED' : 'PLAYING')) : ''" in t)
                                end try
                                return tName & "|||" & tURL & "|||" & jsData
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return ""
            """
            if let output = runAppleScript(script), !output.isEmpty {
                foundData = output
            }
        }

        // 2. Check Google Chrome
        if foundData == nil && (runningBundleIDs.contains("com.google.Chrome") || runningBundleIDs.contains("com.google.Chrome.canary") || runningBundleIDs.contains("com.google.Chrome.beta")) {
            let chromeApp = runningBundleIDs.contains("com.google.Chrome.canary") ? "Google Chrome Canary" : "Google Chrome"
            let script = """
            tell application "\(chromeApp)"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set tURL to URL of t
                            if tURL contains "youtube.com/watch" or tURL contains "youtu.be/" or tURL contains "youtube.com/shorts" or tURL contains "youtube.com/live" or tURL contains "music.youtube.com" then
                                set tTitle to title of t
                                set jsData to ""
                                try
                                    set jsData to (execute t javascript "const v = document.querySelector('video'); v ? (v.currentTime + '|||' + v.duration + '|||' + (v.paused ? 'PAUSED' : 'PLAYING')) : ''")
                                end try
                                return tTitle & "|||" & tURL & "|||" & jsData
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return ""
            """
            if let output = runAppleScript(script), !output.isEmpty {
                foundData = output
            }
        }

        // 3. Check Arc Browser
        if foundData == nil && runningBundleIDs.contains("company.thebrowser.Browser") {
            let script = """
            tell application "Arc"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set tURL to URL of t
                            if tURL contains "youtube.com/watch" or tURL contains "youtu.be/" or tURL contains "youtube.com/shorts" or tURL contains "youtube.com/live" or tURL contains "music.youtube.com" then
                                set tTitle to title of t
                                set jsData to ""
                                try
                                    set jsData to (execute t javascript "const v = document.querySelector('video'); v ? (v.currentTime + '|||' + v.duration + '|||' + (v.paused ? 'PAUSED' : 'PLAYING')) : ''")
                                end try
                                return tTitle & "|||" & tURL & "|||" & jsData
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return ""
            """
            if let output = runAppleScript(script), !output.isEmpty {
                foundData = output
            }
        }

        // 4. Check Brave Browser
        if foundData == nil && (runningBundleIDs.contains("com.brave.Browser") || runningBundleIDs.contains("com.brave.Browser.nightly")) {
            let script = """
            tell application "Brave Browser"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set tURL to URL of t
                            if tURL contains "youtube.com/watch" or tURL contains "youtu.be/" or tURL contains "youtube.com/shorts" or tURL contains "youtube.com/live" or tURL contains "music.youtube.com" then
                                set tTitle to title of t
                                set jsData to ""
                                try
                                    set jsData to (execute t javascript "const v = document.querySelector('video'); v ? (v.currentTime + '|||' + v.duration + '|||' + (v.paused ? 'PAUSED' : 'PLAYING')) : ''")
                                end try
                                return tTitle & "|||" & tURL & "|||" & jsData
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return ""
            """
            if let output = runAppleScript(script), !output.isEmpty {
                foundData = output
            }
        }

        // 5. Check Microsoft Edge
        if foundData == nil && (runningBundleIDs.contains("com.microsoft.edgemac") || runningBundleIDs.contains("com.microsoft.edgemac.Canary")) {
            let script = """
            tell application "Microsoft Edge"
                if (count of windows) > 0 then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set tURL to URL of t
                            if tURL contains "youtube.com/watch" or tURL contains "youtu.be/" or tURL contains "youtube.com/shorts" or tURL contains "youtube.com/live" or tURL contains "music.youtube.com" then
                                set tTitle to title of t
                                set jsData to ""
                                try
                                    set jsData to (execute t javascript "const v = document.querySelector('video'); v ? (v.currentTime + '|||' + v.duration + '|||' + (v.paused ? 'PAUSED' : 'PLAYING')) : ''")
                                end try
                                return tTitle & "|||" & tURL & "|||" & jsData
                            end if
                        end repeat
                    end repeat
                end if
            end tell
            return ""
            """
            if let output = runAppleScript(script), !output.isEmpty {
                foundData = output
            }
        }

        guard let output = foundData, !output.isEmpty else {
            // If YouTube or browser media was previously showing, but the tab is now closed or navigated away
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let current = self.currentTrack, self.isBrowserMediaTrack(current) {
                        self.setCurrentTrack(nil)
                    }
                }
            }
            return false
        }

        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 2 else { return false }

        let rawTitle = parts[0]
        let rawURLString = parts[1]
        let url = URL(string: rawURLString)

        // Extract video ID from URL
        var videoID: String? = nil
        if let url = url {
            let str = url.absoluteString
            if let regex = Self.youtubeVideoIDRegex {
                let range = NSRange(location: 0, length: str.utf16.count)
                if let match = regex.firstMatch(in: str, options: [], range: range), match.numberOfRanges > 1 {
                    if let r = Range(match.range(at: 1), in: str) {
                        videoID = String(str[r])
                    }
                }
            }
        }

        setYouTubeContext(url: url, title: rawTitle)

        var liveElapsed: TimeInterval? = nil
        var liveDuration: TimeInterval? = nil
        var liveIsPlaying: Bool? = nil

        let existingSnapshot = snapshotCurrentTrack()

        // If JS execution failed (e.g. Safari without "Allow JS from Apple Events"),
        // and we already have valid media metadata from MediaRemote, do not overwrite it with zeros.
        if parts.count < 5 {
            if let current = existingSnapshot, current.duration > 0 {
                return true
            }
        }

        // If JS execution succeeded (parts has currentTime, duration, state):
        if parts.count >= 5 {
            if let cur = Double(parts[2].replacingOccurrences(of: ",", with: ".")), cur > 0 { liveElapsed = cur }
            if let dur = Double(parts[3].replacingOccurrences(of: ",", with: ".")), dur > 0 { liveDuration = dur }
            let stateStr = parts[4].trimmingCharacters(in: .whitespacesAndNewlines)
            if stateStr == "PLAYING" { liveIsPlaying = true }
            else if stateStr == "PAUSED" { liveIsPlaying = false }
        }

        let parsed = parseMediaMetadata(
            rawTitle: rawTitle,
            rawArtist: "",
            rawAlbum: "YouTube",
            appName: "YouTube",
            app: nil,
            dict: [:],
            assetURL: url,
            existingArtwork: nil
        )

        // Resolve Duration
        var resolvedDuration: TimeInterval = 0
        if let liveDur = liveDuration, liveDur > 0 {
            resolvedDuration = liveDur
            if let vid = videoID { storeYouTubeDuration(liveDur, for: vid) }
        } else if let vid = videoID {
            if let cached = getCachedYouTubeDuration(for: vid) {
                resolvedDuration = cached > 0 ? cached : 0
            } else {
                fetchYouTubeDuration(videoID: vid)
                resolvedDuration = (existingSnapshot?.title == parsed.title) ? (existingSnapshot?.duration ?? 0) : 0
            }
        } else {
            resolvedDuration = (existingSnapshot?.title == parsed.title) ? (existingSnapshot?.duration ?? 0) : 0
        }

        // Resolve Elapsed Time
        var resolvedElapsed: TimeInterval = 0
        if let liveEl = liveElapsed {
            resolvedElapsed = liveEl
        } else if let current = existingSnapshot, current.title == parsed.title {
            resolvedElapsed = current.elapsedTime
        }

        let cacheKey = "YouTube-\(parsed.title)-\(parsed.artist)"
        let artwork = cachedArtwork(for: cacheKey) ?? parsed.artwork

        let publishYouTubeTrack: (Bool) -> Void = { [weak self] isPlaying in
            guard let self else { return }
            let track = NowPlayingInfo(
                title: parsed.title,
                artist: parsed.artist,
                album: parsed.album,
                duration: resolvedDuration,
                elapsedTime: resolvedElapsed,
                artwork: artwork,
                isPlaying: isPlaying,
                appName: "YouTube",
                accentColor: parsed.accentColor
            )
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard Self.shouldPublishTrackUpdate(track, against: self.currentTrack) else {
                        return
                    }
                    self.setCurrentTrack(track)
                }
            }
        }

        // Priority: live JS data > existing track state > async MediaRemote system state > false
        if let liveState = liveIsPlaying {
            publishYouTubeTrack(liveState)
        } else if let current = existingSnapshot, current.title == parsed.title {
            publishYouTubeTrack(current.isPlaying)
        } else if let mrIsPlaying = mrGetNowPlayingApplicationIsPlaying {
            mrIsPlaying(mediaWorkerQueue) { playing in
                publishYouTubeTrack(playing)
            }
        } else {
            publishYouTubeTrack(false)
        }

        return true
    }

}
