// MediaObserver+MediaRemote.swift
// DynamicNotch / Observers

import Foundation
import AppKit
import Combine
import AVFoundation

extension MediaObserver {

    // MARK: - 1. Universal MediaRemote Engine Setup

    func loadMediaRemoteFrameworkIfNeeded() {
        guard mrHandle == nil else { return }
        mrHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)
        guard let handle = mrHandle else { return }

        if let regSym = dlsym(handle, "MRMediaRemoteRegisterForNowPlayingNotifications") {
            mrRegisterNotifications = unsafeBitCast(regSym, to: MRRegisterFunc.self)
        }
        if let unregSym = dlsym(handle, "MRMediaRemoteUnregisterForNowPlayingNotifications") {
            mrUnregisterNotifications = unsafeBitCast(unregSym, to: MRUnregisterFunc.self)
        }
        if let getSym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
            mrGetNowPlayingInfo = unsafeBitCast(getSym, to: MRGetInfoFunc.self)
        }
        if let getPidSym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationPID") {
            mrGetNowPlayingApplicationPID = unsafeBitCast(getPidSym, to: MRGetPIDFunc.self)
        }
        if let isPlayingSym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") {
            mrGetNowPlayingApplicationIsPlaying = unsafeBitCast(isPlayingSym, to: MRGetIsPlayingFunc.self)
        }
        if let stateSym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationPlaybackState") {
            mrGetNowPlayingApplicationPlaybackState = unsafeBitCast(stateSym, to: MRGetPlaybackStateFunc.self)
        }
        if let cmdSym = dlsym(handle, "MRMediaRemoteSendCommand") {
            mrSendCommand = unsafeBitCast(cmdSym, to: MRSendCommandFunc.self)
        }
    }

    func registerMediaRemoteListeners() {
        guard !isMediaRemoteRegistered else { return }
        isMediaRemoteRegistered = true

        // Register for system-wide Now Playing notifications
        mrRegisterNotifications?(DispatchQueue.main)

        let notificationNames = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationPlaybackStateDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification"
        ]

        for name in notificationNames {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleMediaRemoteNotification(_:)),
                name: NSNotification.Name(name),
                object: nil
            )
        }

        // Register Darwin notification listener for instant system-wide media updates
        let darwinCenter = CFNotificationCenterGetDarwinNotifyCenter()
        let observerPtr = Unmanaged.passUnretained(self).toOpaque()
        let darwinCallback: CFNotificationCallback = { _, observer, _, _, _ in
            guard let observer = observer else { return }
            let mySelf = Unmanaged<MediaObserver>.fromOpaque(observer).takeUnretainedValue()
            guard mySelf.isLifecycleActive() else { return }
            mySelf.mediaWorkerQueue.async { [weak mySelf] in
                guard let mySelf, mySelf.isLifecycleActive() else { return }
                mySelf.queryMediaRemote(isInitial: false)
            }
        }

        let darwinNotifications = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationPlaybackStateDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
            "kMRNowPlayingPlaybackQueueChangedNotification"
        ]

        for name in darwinNotifications {
            CFNotificationCenterAddObserver(
                darwinCenter,
                observerPtr,
                darwinCallback,
                name as CFString,
                nil,
                .deliverImmediately
            )
        }

        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateSyncTimerState()
                }
            }
            .store(in: &cancellables)
    }

    func unregisterMediaRemoteListeners() {
        pauseTimeoutWorkItem?.cancel()
        pauseTimeoutWorkItem = nil
        mediaRemoteSyncTimer?.cancel()
        mediaRemoteSyncTimer = nil
        activeSyncTimerInterval = 0
        cancellables.removeAll()
        DistributedNotificationCenter.default().removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        isDistributedNotificationsRegistered = false
        isWorkspaceObserversRegistered = false
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            nil,
            nil
        )
        if isMediaRemoteRegistered {
            mrUnregisterNotifications?()
            isMediaRemoteRegistered = false
        }
    }

    @MainActor
    func updateSyncTimerState() {
        if isScreenAsleep || !isLifecycleActive() {
            mediaRemoteSyncTimer?.cancel()
            mediaRemoteSyncTimer = nil
            activeSyncTimerInterval = 0
            return
        }

        let targetInterval: TimeInterval
        let targetTolerance: TimeInterval

        if let track = currentTrack, track.isPlaying {
            targetInterval = 3.0
            targetTolerance = 0.5
        } else if currentTrack == nil && isYouTubeDetectionEnabled && hasRunningSupportedBrowser() {
            targetInterval = 8.0
            targetTolerance = 2.0
        } else {
            mediaRemoteSyncTimer?.cancel()
            mediaRemoteSyncTimer = nil
            activeSyncTimerInterval = 0
            return
        }

        if mediaRemoteSyncTimer != nil && abs(activeSyncTimerInterval - targetInterval) < 0.1 {
            return
        }

        mediaRemoteSyncTimer?.cancel()
        activeSyncTimerInterval = targetInterval
        syncTickCount = 0

        mediaRemoteSyncTimer = Timer.publish(every: targetInterval, tolerance: targetTolerance, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                MainActor.assumeIsolated {
                    self.syncTickCount &+= 1
                    if let track = self.currentTrack, track.isPlaying {
                        if track.appName == "Spotify" || track.appName == "Music" {
                            if self.syncTickCount % 2 == 0 {
                                self.syncActivePlayerPositionIfNeeded()
                            }
                        } else {
                            self.queryMediaRemote(isInitial: false)
                        }
                    } else if self.currentTrack == nil && self.isYouTubeDetectionEnabled {
                        self.mediaWorkerQueue.async { [weak self] in
                            guard let self, self.isYouTubeDetectionEnabled, self.snapshotCurrentTrack() == nil else { return }
                            _ = self.pollBrowserYouTubeState()
                        }
                    } else {
                        self.updateSyncTimerState()
                    }
                }
            }
    }

    func hasRunningSupportedBrowser() -> Bool {
        for bundleID in Self.browserBundleIDs {
            if !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
                return true
            }
        }
        return false
    }

    @objc func handleMediaRemoteNotification(_ notification: Notification) {
        guard isLifecycleActive() else { return }
        queryMediaRemote(isInitial: false)
    }

    // MARK: - 2. MediaRemote Query & Universal Parsing

    func queryMediaRemote(isInitial: Bool = false) {
        guard isLifecycleActive() else { return }
        guard let mrGetInfo = mrGetNowPlayingInfo, let mrGetPID = mrGetNowPlayingApplicationPID else {
            return
        }
        guard beginMediaRemoteQuery() else { return }

        mrGetPID(mediaWorkerQueue) { [weak self] pid in
            guard let self else { return }

            mrGetInfo(self.mediaWorkerQueue) { [weak self] dict in
                guard let self else { return }
                guard let dict = dict, !dict.isEmpty else {
                    // Never let an empty MediaRemote dictionary overwrite Spotify or Apple Music!
                    // Both Spotify and Apple Music manage their own authoritative playback states.
                    if let current = self.snapshotCurrentTrack(), current.appName == "Spotify" || current.appName == "Music" {
                        self.finishMediaRemoteQuery()
                        return
                    }
                    if !isInitial, var current = self.snapshotCurrentTrack(), current.isPlaying {
                        current.isPlaying = false
                        current.timestamp = Date()
                        DispatchQueue.main.async {
                            MainActor.assumeIsolated {
                                self.setCurrentTrack(current)
                            }
                        }
                    }
                    self.finishMediaRemoteQuery()
                    return
                }

                if let getPlaybackState = self.mrGetNowPlayingApplicationPlaybackState {
                    getPlaybackState(self.mediaWorkerQueue) { [weak self] stateCode in
                        guard let self else { return }
                        // stateCode: 1 = Playing, 2 = Paused, 3 = Stopped
                        let isStatePlaying: Bool? = (stateCode == 1) ? true : (stateCode == 2 || stateCode == 3 ? false : nil)

                        if let isStatePlaying {
                            self.processMediaRemoteDictionary(dict, pid: pid, isSystemPlaying: isStatePlaying, isInitial: isInitial)
                            self.finishMediaRemoteQuery()
                        } else if let getIsPlaying = self.mrGetNowPlayingApplicationIsPlaying {
                            getIsPlaying(self.mediaWorkerQueue) { [weak self] isSystemPlaying in
                                guard let self else { return }
                                self.processMediaRemoteDictionary(dict, pid: pid, isSystemPlaying: isSystemPlaying, isInitial: isInitial)
                                self.finishMediaRemoteQuery()
                            }
                        } else {
                            self.processMediaRemoteDictionary(dict, pid: pid, isSystemPlaying: nil, isInitial: isInitial)
                            self.finishMediaRemoteQuery()
                        }
                    }
                } else if let getIsPlaying = self.mrGetNowPlayingApplicationIsPlaying {
                    getIsPlaying(self.mediaWorkerQueue) { [weak self] isSystemPlaying in
                        guard let self else { return }
                        self.processMediaRemoteDictionary(dict, pid: pid, isSystemPlaying: isSystemPlaying, isInitial: isInitial)
                        self.finishMediaRemoteQuery()
                    }
                } else {
                    self.processMediaRemoteDictionary(dict, pid: pid, isSystemPlaying: nil, isInitial: isInitial)
                    self.finishMediaRemoteQuery()
                }
            }
        }
    }

    func processMediaRemoteDictionary(_ dict: [String: Any], pid: pid_t, isSystemPlaying: Bool?, isInitial: Bool) {
        let app = NSRunningApplication(processIdentifier: pid)
        let appName = app?.localizedName ?? getLastActiveApp()
        setLastActiveApp(appName)

        let rawTitle  = dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
        let rawArtist = dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
        let rawAlbum  = dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
        let duration = (dict["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0
        let elapsed  = (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
        let rate     = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0

        let existingSnapshot = snapshotCurrentTrack()

        // Robust isPlaying resolution:
        // 1. Explicit positive playback rate
        // 2. Authoritative system isPlaying == true
        // 3. Or elapsed time moving forward relative to currently tracked track
        var isPlaying = (rate > 0.0) || (isSystemPlaying == true)
        if !isPlaying, let current = existingSnapshot, current.title == rawTitle, current.appName == appName {
            if elapsed > current.elapsedTime + 0.3 {
                isPlaying = true
            }
        }

        // Never let a paused background app overwrite an actively playing track from another app!
        if let current = existingSnapshot, current.isPlaying, current.appName != appName, !isPlaying {
            return
        }

        #if DEBUG
        NSLog("[DynamicNotch Media] App: %@ (PID %d), Title: %@, Rate: %.1f, isPlaying: %@", appName, pid, rawTitle, rate, isPlaying ? "YES" : "NO")
        #endif

        // 1. If playback is paused/stopped and nothing is currently tracked,
        // do not resurrect a ghost/stale track from an idle browser or stopped player.
        if !isPlaying && existingSnapshot == nil {
            return
        }

        // 2. Only skip entirely if there's genuinely nothing to show (empty title, not playing, nothing tracked).
        if rawTitle.isEmpty && !isPlaying && existingSnapshot == nil {
            return
        }

        let artworkData = dict["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
        let artwork = resolveMediaRemoteArtwork(from: artworkData)

        // Handle Asset URL (e.g. QuickTime Player local files, video, downloads)
        let rawURL = (dict["kMRMediaRemoteNowPlayingInfoAssetURL"] as? URL)
            ?? (dict["kMRMediaRemoteNowPlayingInfoAssetURL"] as? NSURL as URL?)
            ?? (dict["kMRMediaRemoteNowPlayingInfoAssetURL"] as? String).flatMap { URL(string: $0) }

        // Universal Smart Parser for Browsers, YouTube, and Media Sources
        let parsed = parseMediaMetadata(
            rawTitle: rawTitle,
            rawArtist: rawArtist,
            rawAlbum: rawAlbum,
            appName: appName,
            app: app,
            dict: dict,
            assetURL: rawURL,
            existingArtwork: artwork
        )

        let isYouTubeTrack = parsed.appName.localizedCaseInsensitiveContains("YouTube") ||
            rawTitle.localizedCaseInsensitiveContains("youtube") ||
            rawArtist.localizedCaseInsensitiveContains("youtube") ||
            (rawURL?.absoluteString ?? "").localizedCaseInsensitiveContains("youtube.com") ||
            (rawURL?.absoluteString ?? "").localizedCaseInsensitiveContains("youtu.be")

        if !isYouTubeDetectionEnabled && isYouTubeTrack {
            // YouTube detection is disabled per user preference while preserving full engine
            return
        }

        let cacheKey = "\(parsed.appName)-\(parsed.title)-\(parsed.artist)"
        var finalArtwork = parsed.artwork
        if let art = finalArtwork {
            storeArtwork(art, for: cacheKey)
        } else if let cached = cachedArtwork(for: cacheKey) {
            finalArtwork = cached
        }

        // True live position = elapsed + (now − timestamp) × rate.
        let snapshotDate = dict["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date
        let effectiveRate = (rate > 0) ? rate : (isPlaying ? 1.0 : 0.0)
        let hasElapsedKey = (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] != nil)
        let liveElapsed: TimeInterval

        if let ts = snapshotDate, effectiveRate > 0 {
            let drift = max(0, Date().timeIntervalSince(ts))
            if drift < 86400 {
                liveElapsed = max(0, elapsed + drift * effectiveRate)
            } else {
                liveElapsed = elapsed
            }
        } else if hasElapsedKey {
            liveElapsed = elapsed
        } else if isPlaying, let current = existingSnapshot, current.title == parsed.title, current.elapsedTime > 0 {
            let drift = max(0, Date().timeIntervalSince(current.timestamp))
            liveElapsed = max(0, current.elapsedTime + drift)
        } else {
            liveElapsed = elapsed
        }
        let clampedElapsed = duration > 0 ? min(liveElapsed, duration) : liveElapsed

        var resolvedTrackID: String? = nil
        if parsed.appName.localizedCaseInsensitiveContains("spotify") {
            if let current = existingSnapshot, current.title == parsed.title, let existingID = current.trackID {
                resolvedTrackID = existingID
            } else if let appleID = self.pollSpotifyCurrentTrackID() {
                resolvedTrackID = appleID
            }
        }

        var track = NowPlayingInfo(
            title: parsed.title,
            artist: parsed.artist,
            album: parsed.album,
            duration: duration,
            elapsedTime: clampedElapsed,
            artwork: finalArtwork,
            isPlaying: isPlaying,
            appName: parsed.appName,
            accentColor: parsed.accentColor,
            trackID: resolvedTrackID,
            timestamp: Date()
        )
        var isFav = MediaFavoritesManager.shared.isFavorited(track: track)
        if !isFav, let current = existingSnapshot, current.title == track.title, current.artist == track.artist, current.isFavorited {
            isFav = true
        }
        track.isFavorited = isFav

        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let tid = resolvedTrackID, SpotifyAPIService.shared.isConnected {
                    track.isFavorited = isFav || SpotifyAPIService.shared.isLiked(spotifyURI: tid)
                }
                guard Self.shouldPublishTrackUpdate(track, against: self.currentTrack) else {
                    return
                }
                self.setCurrentTrack(track)
            }
        }
    }

    static func shouldPublishTrackUpdate(_ newTrack: NowPlayingInfo, against existing: NowPlayingInfo?) -> Bool {
        guard let existing else { return true }
        if existing.title != newTrack.title { return true }
        if existing.artist != newTrack.artist { return true }
        if existing.album != newTrack.album { return true }
        if existing.appName != newTrack.appName { return true }
        if existing.isPlaying != newTrack.isPlaying { return true }
        if existing.isFavorited != newTrack.isFavorited { return true }
        if existing.trackID != newTrack.trackID { return true }
        if existing.accentColor != newTrack.accentColor { return true }
        if existing.artwork !== newTrack.artwork { return true }
        if abs(existing.duration - newTrack.duration) > 0.5 { return true }
        if abs(existing.currentLiveElapsed - newTrack.elapsedTime) > 1.6 { return true }
        return false
    }

    func pollSpotifyCurrentTrackID() -> String? {
        let script = "tell application id \"com.spotify.client\" to if player state is playing or player state is paused then return id of current track"
        let result = AppleScriptExecutor.execute(script)
        let output = result.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return output.isEmpty ? nil : output
    }

}
