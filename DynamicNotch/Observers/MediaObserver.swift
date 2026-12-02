// MediaObserver.swift
// DynamicNotch / Observers
//
// Universal Multi-Engine Now Playing Observer engineered for macOS 14 Sonoma,
// macOS 15 Sequoia, and macOS 26 Tahoe.
//
// Architecture & Detection Hierarchy
// ────────────────────────────────────
// 1. Primary Engine: `MediaRemote.framework`
//    Apple's system-wide Now Playing backbone. Natively captures every media player
//    on macOS: QuickTime Player, Safari, Google Chrome, Arc, Spotify, Apple Music,
//    VLC, IINA, Podcasts, Tidal, TV, and any app using AVPlayer/MPNowPlayingInfoCenter.
//    Listens to system notifications:
//    - `kMRMediaRemoteNowPlayingInfoDidChangeNotification`
//    - `kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification`
//    - `kMRMediaRemoteNowPlayingApplicationPlaybackStateDidChangeNotification`
//    - `kMRMediaRemoteNowPlayingApplicationDidChangeNotification`
//
// 2. Secondary Engine: `DistributedNotificationCenter`
//    Dedicated real-time push listeners for Spotify and Apple Music (`playerInfo` &
//    `PlaybackStateChanged`) for ultra-low latency metadata and artwork URL resolution.
//
// 3. Smart Asset URL & Local File Parser:
//    When QuickTime Player or VLC plays a local file (MP3, M4A, MOV, MP4), resolves
//    file URLs, formats song/artist names, and extracts embedded ID3 cover art.
//
// Idle Cleanliness & Pause Retention Rule:
// • On initial launch, only publishes if a media player is actively playing (`isPlaying == true`).
// • When playback is paused, stays active in the notch for 5 minutes (300s) before smoothly collapsing.
// • If the player application quits, collapses immediately.

import Foundation
import AppKit
import Combine
import AVFoundation
import SwiftUI

typealias MRRegisterFunc         = @convention(c) (DispatchQueue) -> Void
typealias MRUnregisterFunc       = @convention(c) () -> Void
typealias MRGetInfoFunc          = @convention(c) (DispatchQueue, @escaping ([String: Any]?) -> Void) -> Void
typealias MRGetPIDFunc           = @convention(c) (DispatchQueue, @escaping (pid_t) -> Void) -> Void
typealias MRGetIsPlayingFunc     = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
typealias MRGetPlaybackStateFunc = @convention(c) (DispatchQueue, @escaping (UInt32) -> Void) -> Void
typealias MRSendCommandFunc      = @convention(c) (UInt32, [String: Any]?) -> Bool

final class MediaObserver: ObservableObject, @unchecked Sendable, ObserverLifecycleManaging {

    // MARK: - Published State

    @Published private(set) var currentTrack: NowPlayingInfo? = nil

    @MainActor var onAccessibilityPermissionRequired: (() -> Void)? = nil

    @MainActor
    func assignCurrentTrack(_ track: NowPlayingInfo?) {
        setTrackSnapshot(track)
        self.currentTrack = track
    }

    @MainActor
    func updateCurrentTrackFavoriteState(isFavorited: Bool, trackID: String? = nil) {
        guard var track = currentTrack else { return }
        track.isFavorited = isFavorited
        if let trackID, !trackID.isEmpty {
            track.trackID = trackID
        }
        assignCurrentTrack(track)
        NowPlayingViewModel.shared.isFavorited = isFavorited
    }

    // MARK: - Private Properties

    let artworkCacheStore = MediaArtworkCache()

    func cachedArtwork(for key: String) -> NSImage? {
        artworkCacheStore.cachedArtwork(for: key)
    }

    func storeArtwork(_ image: NSImage, for key: String) {
        artworkCacheStore.storeArtwork(image, for: key)
    }

    func resolveMediaRemoteArtwork(from data: Data?) -> NSImage? {
        artworkCacheStore.resolveMediaRemoteArtwork(from: data)
    }

    func clearLastMediaRemoteArtwork() {
        artworkCacheStore.clearLastMediaRemoteArtwork()
    }

    static func decodeDownsampledArtwork(from data: Data, maxPixelSize: Int = MediaArtworkCache.maxCachedArtworkPixelSize) -> NSImage? {
        MediaArtworkCache.decodeDownsampledArtwork(from: data, maxPixelSize: maxPixelSize)
    }

    static func downsampleArtworkIfNeeded(_ image: NSImage, maxPixelSize: Int = MediaArtworkCache.maxCachedArtworkPixelSize) -> NSImage {
        MediaArtworkCache.downsampleArtworkIfNeeded(image, maxPixelSize: maxPixelSize)
    }

    let stateLock = NSLock()
    var _trackSnapshot: NowPlayingInfo? = nil
    var _lastActiveApp: String = "QuickTime Player"
    var _lastKnownYouTubeURL: URL? = nil
    var _lastKnownYouTubeTitle: String? = nil
    var youtubeDurationCache: [String: TimeInterval] = [:]
    var youtubeDurationOrder: [String] = []
    var inFlightYouTubeDurationIDs: Set<String> = []
    var isMediaRemoteQueryInFlight: Bool = false
    var needsFollowUpMediaRemoteQuery: Bool = false
    var isPositionSyncInFlight: Bool = false
    var _isLifecycleStarted: Bool = true
    var _isLifecyclePaused: Bool = false
    var isMediaRemoteRegistered: Bool = false
    var isDistributedNotificationsRegistered: Bool = false
    var isWorkspaceObserversRegistered: Bool = false

    static let maxYouTubeDurationCacheCount = 50
    var pauseTimeoutWorkItem: DispatchWorkItem?
    var mediaRemoteSyncTimer: AnyCancellable?
    var activeSyncTimerInterval: TimeInterval = 0
    var isScreenAsleep: Bool = false
    var syncTickCount: Int = 0
    var cancellables = Set<AnyCancellable>()

    static let leadingBadgeRegex = try? NSRegularExpression(pattern: #"^\(\d+\)\s*"#)
    static let clutterTagRegexes: [NSRegularExpression] = [
        #"\s*[\(\[]Official\s+Music\s+Video[\)\]]"#,
        #"\s*[\(\[]Official\s+Video[\)\]]"#,
        #"\s*[\(\[]Official\s+Audio[\)\]]"#,
        #"\s*[\(\[]Official\s+HD\s+Video[\)\]]"#,
        #"\s*[\(\[]Official\s+4K\s+Video[\)\]]"#,
        #"\s*[\(\[]Music\s+Video[\)\]]"#,
        #"\s*[\(\[]Lyric\s+Video[\)\]]"#,
        #"\s*[\(\[]FULL-HD[\)\]]"#,
        #"\s*[\(\[]4K[\)\]]"#,
        #"\s*[\(\[]HD[\)\]]"#,
        #"\s*[\(\[]Video[\)\]]"#,
        #"\s*[\(\[]Audio[\)\]]"#,
        #"\s*[\(\[]Lyrics[\)\]]"#,
        #"\s*[\(\[]Clip\s+Officiel[\)\]]"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }
    static let youtubeVideoIDRegex = try? NSRegularExpression(pattern: #"(?:v=|youtu\.be\/|embed\/|vi\/)([a-zA-Z0-9_-]{11})"#)
    static let approxDurationRegex = try? NSRegularExpression(pattern: #""approxDurationMs":"([0-9]+)""#)
    static let lengthSecondsRegex = try? NSRegularExpression(pattern: #""lengthSeconds":"([0-9]+)""#)


    // MARK: - Thread-Safe Shared State Accessors

    func snapshotCurrentTrack() -> NowPlayingInfo? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _trackSnapshot
    }

    func setTrackSnapshot(_ track: NowPlayingInfo?) {
        stateLock.lock()
        _trackSnapshot = track
        stateLock.unlock()
    }

    func getLastActiveApp() -> String {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _lastActiveApp
    }

    func setLastActiveApp(_ appName: String) {
        stateLock.lock()
        _lastActiveApp = appName
        stateLock.unlock()
    }

    func getYouTubeContext() -> (url: URL?, title: String?) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (_lastKnownYouTubeURL, _lastKnownYouTubeTitle)
    }

    func setYouTubeContext(url: URL?, title: String?) {
        stateLock.lock()
        _lastKnownYouTubeURL = url
        _lastKnownYouTubeTitle = title
        stateLock.unlock()
    }

    func getCachedYouTubeDuration(for videoID: String) -> TimeInterval? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return youtubeDurationCache[videoID]
    }

    func storeYouTubeDuration(_ duration: TimeInterval, for videoID: String) {
        stateLock.lock()
        if youtubeDurationCache[videoID] == nil {
            youtubeDurationOrder.append(videoID)
        }
        youtubeDurationCache[videoID] = duration
        while youtubeDurationCache.count > Self.maxYouTubeDurationCacheCount, !youtubeDurationOrder.isEmpty {
            let oldestID = youtubeDurationOrder.removeFirst()
            youtubeDurationCache.removeValue(forKey: oldestID)
        }
        stateLock.unlock()
    }

    func beginYouTubeDurationFetch(for videoID: String) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        if youtubeDurationCache[videoID] != nil || inFlightYouTubeDurationIDs.contains(videoID) {
            return false
        }
        inFlightYouTubeDurationIDs.insert(videoID)
        return true
    }

    func endYouTubeDurationFetch(for videoID: String) {
        stateLock.lock()
        inFlightYouTubeDurationIDs.remove(videoID)
        stateLock.unlock()
    }

    func beginMediaRemoteQuery() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        if isMediaRemoteQueryInFlight {
            needsFollowUpMediaRemoteQuery = true
            return false
        }
        isMediaRemoteQueryInFlight = true
        return true
    }

    func finishMediaRemoteQuery() {
        stateLock.lock()
        isMediaRemoteQueryInFlight = false
        let shouldRunFollowUp = needsFollowUpMediaRemoteQuery
        needsFollowUpMediaRemoteQuery = false
        stateLock.unlock()

        if shouldRunFollowUp {
            mediaWorkerQueue.async { [weak self] in
                self?.queryMediaRemote(isInitial: false)
            }
        }
    }

    func beginPositionSync() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        if isPositionSyncInFlight {
            return false
        }
        isPositionSyncInFlight = true
        return true
    }

    func endPositionSync() {
        stateLock.lock()
        isPositionSyncInFlight = false
        stateLock.unlock()
    }

    func isLifecycleActive() -> Bool {
        stateLock.lock()
        let active = _isLifecycleStarted && !_isLifecyclePaused
        stateLock.unlock()
        return active
    }

    /// Keep paused music active in the notch for 5 minutes (300 seconds) before hiding.
    let pausedRetentionDuration: TimeInterval = 5 * 60

    /// Master toggle for YouTube media detection across browsers and native apps.
    /// Default is `false` to disable YouTube detection per user preference while preserving all underlying code.
    var isYouTubeDetectionEnabled: Bool {
        get {
            UserDefaults.standard.bool(forKey: "enableYouTubeDetection")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "enableYouTubeDetection")
        }
    }

    // MARK: - Browser & Media Identification Helpers

    static let browserBundleIDs: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.canary", "com.google.Chrome.beta",
        "com.apple.Safari", "com.apple.SafariTechnologyPreview",
        "company.thebrowser.Browser",
        "com.brave.Browser", "com.brave.Browser.nightly",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Canary",
        "org.mozilla.firefox", "org.mozilla.nightly",
        "com.operasoftware.Opera", "com.operasoftware.OperaNext",
        "com.vivaldi.Vivaldi", "com.kagi.kagimacOS"
    ]

    func isBrowserApp(_ appName: String, bundleID: String? = nil) -> Bool {
        if let bundleID, Self.browserBundleIDs.contains(bundleID) { return true }
        let browserNames = ["Safari", "Chrome", "Arc", "Brave", "Edge", "Firefox", "Opera", "Vivaldi", "Orion"]
        return browserNames.contains { appName.localizedCaseInsensitiveContains($0) }
    }

    func isBrowserMediaTrack(_ track: NowPlayingInfo?) -> Bool {
        guard let track else { return false }
        if track.appName.localizedCaseInsensitiveContains("YouTube") { return true }
        if track.artist.localizedCaseInsensitiveContains("YouTube") { return true }
        if track.album.localizedCaseInsensitiveContains("YouTube") { return true }
        return isBrowserApp(track.appName)
    }

    // MediaRemote function pointers
    var mrHandle: UnsafeMutableRawPointer?
    var mrRegisterNotifications: MRRegisterFunc?
    var mrUnregisterNotifications: MRUnregisterFunc?
    var mrGetNowPlayingInfo: MRGetInfoFunc?
    var mrGetNowPlayingApplicationPID: MRGetPIDFunc?
    var mrGetNowPlayingApplicationIsPlaying: MRGetIsPlayingFunc?
    var mrGetNowPlayingApplicationPlaybackState: MRGetPlaybackStateFunc?
    var mrSendCommand: MRSendCommandFunc?
    let mediaWorkerQueue = DispatchQueue(label: "com.dynamicnotch.media.worker", qos: .userInitiated)

    // MARK: - Init / Deinit

    init(autoStart: Bool = true) {
        _isLifecycleStarted = autoStart
        guard autoStart else { return }
        loadMediaRemoteFrameworkIfNeeded()
        registerMediaRemoteListeners()
        registerDistributedNotifications()
        registerWorkspaceTerminationObserver()
    }

    deinit {
        stateLock.lock()
        _isLifecycleStarted = false
        stateLock.unlock()
        unregisterMediaRemoteListeners()
        if let handle = mrHandle {
            dlclose(handle)
            mrHandle = nil
        }
    }

    @MainActor
    func start() {
        stateLock.lock()
        let alreadyStarted = _isLifecycleStarted
        let paused = _isLifecyclePaused
        if !alreadyStarted {
            _isLifecycleStarted = true
        }
        stateLock.unlock()
        guard !alreadyStarted else { return }

        loadMediaRemoteFrameworkIfNeeded()
        registerMediaRemoteListeners()
        registerDistributedNotifications()
        registerWorkspaceTerminationObserver()
        if !paused && !isScreenAsleep {
            fetchCurrentInfo()
        }
        updateSyncTimerState()
    }

    @MainActor
    func stop() {
        stateLock.lock()
        let currentlyStarted = _isLifecycleStarted
        if currentlyStarted {
            _isLifecycleStarted = false
        }
        stateLock.unlock()
        guard currentlyStarted else { return }

        unregisterMediaRemoteListeners()
        setCurrentTrack(nil, updateLifecycle: false)
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        stateLock.lock()
        let changed = (_isLifecyclePaused != paused)
        let started = _isLifecycleStarted
        if changed {
            _isLifecyclePaused = paused
        }
        stateLock.unlock()
        guard changed else { return }

        if paused {
            updateSyncTimerState()
        } else if started && !isScreenAsleep {
            fetchCurrentInfo()
            updateSyncTimerState()
        }
    }


    @MainActor
    func setCurrentTrack(_ track: NowPlayingInfo?, updateLifecycle: Bool = true) {
        setTrackSnapshot(track)
        self.currentTrack = track
        if let track {
            NowPlayingViewModel.shared.sync(with: track)
            if updateLifecycle {
                self.handlePlaybackStateChange(isPlaying: track.isPlaying)
            }
        } else {
            setYouTubeContext(url: nil, title: nil)
            clearLastMediaRemoteArtwork()
            cancelPauseTimeout()
            NowPlayingViewModel.shared.clearTrack()
        }
        updateSyncTimerState()
    }

}
