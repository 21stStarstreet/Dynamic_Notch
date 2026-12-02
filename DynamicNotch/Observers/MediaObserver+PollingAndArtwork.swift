// MediaObserver+PollingAndArtwork.swift
// DynamicNotch / Observers

import Foundation
import AppKit

extension MediaObserver {

    // MARK: - 5. Initial Polling & Artwork Retrieval

    /// Only activates Now Playing on launch if a player is **currently playing**.
    func fetchCurrentInfo() {
        queryMediaRemote(isInitial: true)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let runningBundleIDs = Set(
                NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
            )

            if runningBundleIDs.contains("com.spotify.client") {
                if self.pollSpotifyState() { return }
            }

            if runningBundleIDs.contains("com.apple.Music") {
                if self.pollAppleMusicState() { return }
            }

            let browserIDs: Set<String> = [
                "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "com.brave.Browser", "com.microsoft.edgemac"
            ]
            if !runningBundleIDs.isDisjoint(with: browserIDs) && self.isYouTubeDetectionEnabled {
                // Give MediaRemote 0.5s to populate authoritative state before falling back to browser tab inspection
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self, self.isYouTubeDetectionEnabled else { return }
                        self.updateSyncTimerState()
                        if self.currentTrack == nil {
                            self.mediaWorkerQueue.async { [weak self] in
                                _ = self?.pollBrowserYouTubeState()
                            }
                        }
                    }
                }
            }
        }
    }

    func pollSpotifyState() -> Bool {
        let scriptSource = """
        tell application id "com.spotify.client"
            try
                if (player state as text) contains "play" then
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    set tDur to duration of current track
                    set tPos to player position
                    set tArt to artwork url of current track
                    try
                        set tId to id of current track
                    on error
                        set tId to ""
                    end try
                    return tName & "|||" & tArtist & "|||" & tAlbum & "|||" & (tDur as string) & "|||" & (tPos as string) & "|||PLAYING|||" & tArt & "|||" & tId
                end if
            end try
        end tell
        return ""
        """

        guard let output = runAppleScript(scriptSource), !output.isEmpty else {
            return false
        }

        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 6 else { return false }

        let title  = parts[0]
        let artist = parts[1]
        let album  = parts[2]
        let rawDur = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        let duration = rawDur > 1000 ? rawDur / 1000.0 : rawDur
        let elapsed  = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let artURLString = parts.count >= 7 ? parts[6] : ""
        let trackID = parts.count >= 8 ? parts[7] : ""

        guard !title.isEmpty else { return false }

        setLastActiveApp("Spotify")
        let cacheKey = "Spotify-\(title)-\(artist)-\(album)"

        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.cancelPauseTimeout()
                var track = NowPlayingInfo(
                    title: title,
                    artist: artist,
                    album: album,
                    duration: duration,
                    elapsedTime: elapsed,
                    artwork: self.cachedArtwork(for: cacheKey),
                    isPlaying: true,
                    appName: "Spotify",
                    trackID: trackID.isEmpty ? nil : trackID
                )
                let isFav = MediaFavoritesManager.shared.isFavorited(track: track)
                track.isFavorited = isFav

                if !trackID.isEmpty && SpotifyAPIService.shared.isConnected {
                    track.isFavorited = isFav || SpotifyAPIService.shared.isLiked(spotifyURI: trackID)
                }
                self.setCurrentTrack(track)
            }
        }

        if !artURLString.isEmpty, let url = URL(string: artURLString) {
            downloadArtwork(from: url, cacheKey: cacheKey)
        }
        return true
    }

    func pollAppleMusicState() -> Bool {
        let scriptSource = """
        tell application id "com.apple.Music"
            try
                if (player state as text) contains "play" then
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    set tDur to duration of current track
                    set tPos to player position
                    try
                        set tFav to (favorited of current track) as string
                    on error
                        set tFav to "false"
                    end try
                    return tName & "|||" & tArtist & "|||" & tAlbum & "|||" & (tDur as string) & "|||" & (tPos as string) & "|||PLAYING|||" & tFav
                end if
            end try
        end tell
        return ""
        """

        guard let output = runAppleScript(scriptSource), !output.isEmpty else {
            return false
        }

        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 6 else { return false }

        let title  = parts[0]
        let artist = parts[1]
        let album  = parts[2]
        let duration = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        let elapsed  = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let isFav = parts.count >= 7 ? (parts[6].lowercased() == "true") : false

        guard !title.isEmpty else { return false }

        setLastActiveApp("Music")
        let cacheKey = "Music-\(title)-\(artist)-\(album)"

        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.cancelPauseTimeout()
                var track = NowPlayingInfo(
                    title: title,
                    artist: artist,
                    album: album,
                    duration: duration,
                    elapsedTime: elapsed,
                    artwork: self.cachedArtwork(for: cacheKey),
                    isPlaying: true,
                    appName: "Music",
                    isFavorited: isFav
                )
                track.isFavorited = isFav || MediaFavoritesManager.shared.isFavorited(track: track)
                self.setCurrentTrack(track)
            }
        }

        fetchAppleMusicArtwork(for: cacheKey)
        return true
    }

    func fetchSpotifyArtwork(for cacheKey: String) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let script = """
            tell application "Spotify"
                return artwork url of current track
            end tell
            """
            guard let urlString = self?.runAppleScript(script),
                  let url = URL(string: urlString) else { return }
            self?.downloadArtwork(from: url, cacheKey: cacheKey)
        }
    }

    func fetchAppleMusicArtwork(for cacheKey: String) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let script = """
            tell application "Music"
                if (count of artworks of current track) > 0 then
                    return raw data of artwork 1 of current track
                end if
            end tell
            """
            let result = AppleScriptExecutor.executeData(script)
            guard result.errorMessage == nil, let data = result.data, !data.isEmpty,
                  let image = Self.decodeDownsampledArtwork(from: data) else { return }

            _ = image.dominantAccentColor()
            self?.storeArtwork(image, for: cacheKey)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if var track = self?.currentTrack {
                        track.setArtwork(image)
                        self?.setCurrentTrack(track, updateLifecycle: false)
                    }
                }
            }
        }
    }

    func downloadArtwork(from url: URL, cacheKey: String) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let image = Self.decodeDownsampledArtwork(from: data) else { return }
            _ = image.dominantAccentColor()
            self?.storeArtwork(image, for: cacheKey)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if var track = self?.currentTrack {
                        track.setArtwork(image)
                        self?.setCurrentTrack(track, updateLifecycle: false)
                    }
                }
            }
        }.resume()
    }

}
