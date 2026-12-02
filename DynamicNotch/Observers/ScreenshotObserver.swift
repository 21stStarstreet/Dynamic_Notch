// ScreenshotObserver.swift
// DynamicNotch / Observers
//
// Bulletproof multi-tier detection engine for macOS screenshots:
//
// Tier 1: System Screencapture UI Lifecycle Observer (NSWorkspace)
//         Detects when `com.apple.screencaptureui` terminates or deactivates
//         (Cmd+Shift+3/4/5) and immediately triggers an instantaneous scan.
// Tier 2: Kernel FSEventStream with Hierarchy Deduplication
//         Monitors Desktop, custom screenshot directories (including location-last),
//         Downloads, Pictures, and Screenshot subfolders with zero dropped events.
// Tier 3: Directory Modification Poller (0.5s timer)
//         Zero-CPU folder mtime comparison across all monitored screenshot folders.
//         Also dynamically syncs macOS screenshot location changes every 3s.
// Tier 4: Clipboard Image Observer (NSPasteboard)
//         Detects screenshots taken to clipboard (Cmd+Ctrl+Shift+3/4).

import Foundation
import AppKit
import Combine
import CoreServices
import Darwin
import ImageIO
import UniformTypeIdentifiers

// MARK: - ScreenshotObserver

final class ScreenshotObserver: ObservableObject, ObserverLifecycleManaging {

    // MARK: - Published State

    @Published private(set) var screenshotEvent: ScreenshotItem?

    // MARK: - Private State

    private var eventStream: FSEventStreamRef?
    private var workspaceObservers: [NSObjectProtocol] = []

    /// Ancestor root directories passed to FSEventStreamCreate (deduplicated to prevent overlapping streams)
    private var fseventRoots: [URL] = []

    /// All specific directories tracked across FSEvents and `screencaptureui` scans
    private let folderStateLock = NSLock()
    private var _monitoredFolders: [URL] = []
    private var monitoredFolders: [URL] {
        get {
            folderStateLock.lock()
            defer { folderStateLock.unlock() }
            return _monitoredFolders
        }
        set {
            folderStateLock.lock()
            _monitoredFolders = newValue
            folderStateLock.unlock()
        }
    }
    private var activeSharePickerDelegate: NSSharingServicePickerDelegate?

    // Thread-safe, bounded (FIFO <= 500) set of paths already claimed for alert delivery
    private let handledLock = NSLock()
    private var _handledPaths: Set<String> = []
    private var _handledOrder: [String] = []
    private static let maxHandledPaths = 500

    private func markHandled(_ path: String) {
        let normalized = (path as NSString).standardizingPath
        handledLock.lock()
        if _handledPaths.insert(normalized).inserted {
            _handledOrder.append(normalized)
            if _handledOrder.count > Self.maxHandledPaths {
                let evicted = _handledOrder.removeFirst()
                _handledPaths.remove(evicted)
            }
        }
        handledLock.unlock()
    }

    private func tryMarkHandled(_ path: String) -> Bool {
        let normalized = (path as NSString).standardizingPath
        handledLock.lock()
        defer { handledLock.unlock() }
        guard _handledPaths.insert(normalized).inserted else { return false }
        _handledOrder.append(normalized)
        if _handledOrder.count > Self.maxHandledPaths {
            let evicted = _handledOrder.removeFirst()
            _handledPaths.remove(evicted)
        }
        return true
    }

    private func isHandled(_ path: String) -> Bool {
        let normalized = (path as NSString).standardizingPath
        handledLock.lock()
        defer { handledLock.unlock() }
        return _handledPaths.contains(normalized)
    }

    let validExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff"]
    let processingQueue = DispatchQueue(label: "com.dynamicnotch.ssobserver.processing", qos: .userInitiated)
    private let pasteboardSubscriberID = UUID()

    // Thread-safe tracking for last `screencaptureui` finish timestamp
    private let screencaptureTimeLock = NSLock()
    private var _lastScreencaptureuiEventTime: Date?
    private func recordScreencaptureUIEvent() {
        screencaptureTimeLock.lock()
        _lastScreencaptureuiEventTime = Date()
        screencaptureTimeLock.unlock()
    }
    private func isScreencaptureUIRecentlyActive(within interval: TimeInterval) -> Bool {
        screencaptureTimeLock.lock()
        let lastTime = _lastScreencaptureuiEventTime
        screencaptureTimeLock.unlock()
        guard let lastTime else { return false }
        return Date().timeIntervalSince(lastTime) <= interval
    }

    private var _cachedCustomScreenshotName: String? = nil
    private var cachedCustomScreenshotName: String? {
        get {
            folderStateLock.lock()
            defer { folderStateLock.unlock() }
            return _cachedCustomScreenshotName
        }
        set {
            folderStateLock.lock()
            _cachedCustomScreenshotName = newValue
            folderStateLock.unlock()
        }
    }
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false
    private var lifecycleGeneration: UInt64 = 0

    // MARK: - Init / Deinit

    init(autoStart: Bool = true) {
        self.isLifecycleStarted = autoStart
        guard autoStart else { return }
        #if DEBUG
        print("[ScreenshotObserver] 🚀 Başlatılıyor (arka plan indeksleme)...")
        #endif
        Task { @MainActor [weak self] in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
            self.beginAsyncWatching()
        }
    }

    deinit {
        let subscriberID = pasteboardSubscriberID
        Task { @MainActor in
            PasteboardMonitorService.shared.unsubscribe(id: subscriberID)
        }
        stopWatching()
        #if DEBUG
        print("[ScreenshotObserver] 🛑 Durduruldu.")
        #endif
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            beginAsyncWatching()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        lifecycleGeneration &+= 1
        PasteboardMonitorService.shared.unsubscribe(id: pasteboardSubscriberID)
        stopWatching()
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            lifecycleGeneration &+= 1
            PasteboardMonitorService.shared.unsubscribe(id: pasteboardSubscriberID)
            if let stream = eventStream {
                FSEventStreamStop(stream)
            }
        } else if isLifecycleStarted {
            subscribeToPasteboard()
            if let stream = eventStream {
                FSEventStreamStart(stream)
                if workspaceObservers.isEmpty {
                    setupWorkspaceAppObserver()
                }
                scheduleRefreshWatchedFolders()
            } else {
                beginAsyncWatching()
            }
        }
    }

    @MainActor
    private func subscribeToPasteboard() {
        PasteboardMonitorService.shared.subscribe(id: pasteboardSubscriberID) { [weak self] change in
            self?.handlePasteboardChange(change)
        }
    }

    @MainActor
    private func beginAsyncWatching() {
        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration

        if workspaceObservers.isEmpty {
            setupWorkspaceAppObserver()
        }
        subscribeToPasteboard()
        scheduleAsyncFolderResolution(generation: generation)
    }

    private func scheduleAsyncFolderResolution(generation: UInt64) {
        processingQueue.async { [weak self] in
            guard let self else { return }
            let resolvedRoots = self.resolveWatchedFolders()
            let folderPaths = self.monitoredFolders.map(\.path)

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard self.lifecycleGeneration == generation,
                      self.isLifecycleStarted,
                      !self.isLifecyclePaused else { return }

                self.fseventRoots = resolvedRoots
                if self.eventStream == nil {
                    self.setupFSEventStream()
                }
                #if DEBUG
                print("[ScreenshotObserver] ✅ İzleme katmanları aktif. İzlenen klasörler: \(folderPaths)")
                #else
                _ = folderPaths
                #endif
            }
        }
    }

    private func scheduleRefreshWatchedFolders() {
        processingQueue.async { [weak self] in
            self?.refreshWatchedFoldersIfChanged()
        }
    }

    // MARK: - Directory Resolution

    /// Resolves the primary screenshot destination set by macOS.
    /// In macOS, terminal commands write to `location`, while the native Screenshot UI
    /// (Cmd+Shift+5 -> Options -> Other Location) writes to `location-last`.
    static func primaryScreenshotDirectory() -> URL {
        CFPreferencesAppSynchronize("com.apple.screencapture" as CFString)

        // 1. "location" preference (set by terminal: defaults write com.apple.screencapture location ...)
        if let raw = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String,
           !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let expanded = NSString(string: raw).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded).standardizedFileURL
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                #if DEBUG
                print("[ScreenshotObserver] 📁 com.apple.screencapture (location): \(url.path)")
                #endif
                return url
            }
        }

        // 2. "location-last" preference (set by native macOS Screenshot utility GUI)
        if let rawLast = CFPreferencesCopyAppValue("location-last" as CFString, "com.apple.screencapture" as CFString) as? String,
           !rawLast.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let expanded = NSString(string: rawLast).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded).standardizedFileURL
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                #if DEBUG
                print("[ScreenshotObserver] 📁 com.apple.screencapture (location-last): \(url.path)")
                #endif
                return url
            }
        }

        // 3. Fallback to Desktop
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSString(string: "~/Desktop").expandingTildeInPath)
        #if DEBUG
        print("[ScreenshotObserver] 📁 Masaüstü varsayılan hedefi: \(desktop.path)")
        #endif
        return desktop.standardizedFileURL
    }

    /// Legacy alias for primaryScreenshotDirectory
    static func resolvedScreenshotDirectory() -> URL {
        primaryScreenshotDirectory()
    }

    /// Helper to find subdirectories matching common screenshot naming patterns
    private static func findScreenshotSubdirectories(in parent: URL) -> [URL] {
        var results: [URL] = []
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: parent,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return results }

        let keywords = ["ekran", "screenshot", "goruntu", "görüntü", "resim", "capture"]

        for fileURL in contents {
            guard let vals = try? fileURL.resourceValues(forKeys: [.isDirectoryKey]),
                  vals.isDirectory == true else { continue }

            let name = fileURL.lastPathComponent.lowercased()
            let matches = keywords.contains { name.contains($0) }
            if matches {
                results.append(fileURL.standardizedFileURL)

                // Also check 1 level deeper (e.g. Desktop/Ekran Görüntüleri/Tüm alınan SS'ler)
                if let subContents = try? fm.contentsOfDirectory(
                    at: fileURL,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) {
                    for subURL in subContents {
                        if let subVals = try? subURL.resourceValues(forKeys: [.isDirectoryKey]),
                           subVals.isDirectory == true {
                            results.append(subURL.standardizedFileURL)
                        }
                    }
                }
            }
        }
        return results
    }

    /// Resolves watched directories and seeds pre-existing files on `processingQueue`, returning deduplicated FSEvent roots.
    private func resolveWatchedFolders() -> [URL] {
        var specificFolders: [URL] = []
        var seenPaths = Set<String>()

        func addFolder(_ url: URL) {
            let std = url.standardizedFileURL
            let path = std.path
            guard !seenPaths.contains(path) else { return }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                seenPaths.insert(path)
                specificFolders.append(std)
            }
        }

        // 1. Primary screenshot destination (reads "location" & "location-last")
        let primary = Self.primaryScreenshotDirectory()
        addFolder(primary)
        if let customName = CFPreferencesCopyAppValue("name" as CFString, "com.apple.screencapture" as CFString) as? String,
           !customName.isEmpty {
            cachedCustomScreenshotName = customName.lowercased()
        } else {
            cachedCustomScreenshotName = nil
        }

        // 2. Secondary preferences if "location" and "location-last" differ
        if let raw = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String,
           !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            addFolder(URL(fileURLWithPath: NSString(string: raw).expandingTildeInPath))
        }
        if let rawLast = CFPreferencesCopyAppValue("location-last" as CFString, "com.apple.screencapture" as CFString) as? String,
           !rawLast.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            addFolder(URL(fileURLWithPath: NSString(string: rawLast).expandingTildeInPath))
        }

        // 3. Desktop and any screenshot subfolders on Desktop
        if let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first {
            addFolder(desktop)
            Self.findScreenshotSubdirectories(in: desktop).forEach { addFolder($0) }
        }

        // 4. Pictures and any screenshot subfolders in Pictures
        if let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first {
            addFolder(pictures)
            addFolder(pictures.appendingPathComponent("Screenshots"))
            Self.findScreenshotSubdirectories(in: pictures).forEach { addFolder($0) }
        }

        // 5. Downloads
        if let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            addFolder(downloads)
        }

        // 6. Documents and Screenshots subfolder in Documents
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            addFolder(documents.appendingPathComponent("Screenshots"))
            Self.findScreenshotSubdirectories(in: documents).forEach { addFolder($0) }
        }

        monitoredFolders = specificFolders

        // Build deduplicated roots for FSEventStream:
        // FSEvents watches recursively, so we eliminate any path whose ancestor is already in uniqueRoots.
        var uniqueRoots: [URL] = []
        for candidate in specificFolders {
            let candidatePath = candidate.path
            let isSubfolderOfExisting = uniqueRoots.contains { root in
                let rootPath = root.path
                return candidatePath == rootPath || candidatePath.hasPrefix(rootPath + "/")
            }
            if !isSubfolderOfExisting {
                uniqueRoots.removeAll { existing in
                    let existingPath = existing.path
                    return existingPath.hasPrefix(candidatePath + "/")
                }
                uniqueRoots.append(candidate)
            }
        }

        // Seed only recent pre-existing screenshots (<= 120s) so old files don't thrash the bounded FIFO set
        let now = Date()
        for folder in specificFolders {
            if let files = try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) {
                for file in files where validExtensions.contains(file.pathExtension.lowercased()) {
                    let vals = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
                    let fileDate = vals?.creationDate ?? vals?.contentModificationDate ?? Date.distantPast
                    let elapsed = now.timeIntervalSince(fileDate)
                    if elapsed > 8.0 && elapsed <= 120.0 {
                        markHandled(file.standardizedFileURL.path)
                    }
                }
            }
        }

        return uniqueRoots
    }

    /// Dynamically re-checks com.apple.screencapture preferences on `processingQueue`. If screenshot folder changed, updates live watchers on main.
    private func refreshWatchedFoldersIfChanged() {
        let currentPrimary = Self.primaryScreenshotDirectory()
        if let customName = CFPreferencesCopyAppValue("name" as CFString, "com.apple.screencapture" as CFString) as? String,
           !customName.isEmpty {
            cachedCustomScreenshotName = customName.lowercased()
        } else {
            cachedCustomScreenshotName = nil
        }
        let isKnown = monitoredFolders.contains { $0.path == currentPrimary.path }
        if !isKnown {
            #if DEBUG
            print("[ScreenshotObserver] 🔄 Ekran görüntüsü hedefi değişti: \(currentPrimary.path). İzleyiciler güncelleniyor...")
            #endif
            let updatedRoots = resolveWatchedFolders()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.fseventRoots = updatedRoots
                self.restartFSEventStream()
            }
        }
    }

    // MARK: - Tier 1: Screencapture App Lifecycle Observer (Instantaneous)

    private func setupWorkspaceAppObserver() {
        let center = NSWorkspace.shared.notificationCenter

        // Fires the exact instant screencapture completes (selection mouse-up or Cmd+Shift+3 capture)
        let termObs = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.screencaptureui" else { return }
            #if DEBUG
            print("[ScreenshotObserver] ⚡️ screencaptureui kapandı! Anlık tarama başlatılıyor...")
            #endif
            self.recordScreencaptureUIEvent()
            self.handleScreencaptureUIEnded()
        }
        workspaceObservers.append(termObs)

        let deactObs = center.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.screencaptureui" else { return }
            #if DEBUG
            print("[ScreenshotObserver] ⚡️ screencaptureui pasife geçti! Taranıyor...")
            #endif
            self.recordScreencaptureUIEvent()
            self.handleScreencaptureUIEnded()
        }
        workspaceObservers.append(deactObs)

        let wakeObs = center.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                if self.eventStream != nil {
                    self.scheduleRefreshWatchedFolders()
                } else {
                    self.beginAsyncWatching()
                }
            }
        }
        workspaceObservers.append(wakeObs)
    }

    private func handleScreencaptureUIEnded() {
        processingQueue.async { [weak self] in
            guard let self else { return }
            self.refreshWatchedFoldersIfChanged()
            self.scanAllWatchedFoldersSynchronously()
        }
    }

    // MARK: - Tier 2: Kernel FSEventStream

    private func setupFSEventStream() {
        guard !fseventRoots.isEmpty else { return }

        let pathsToWatch = fseventRoots.map(\.path) as CFArray
        #if DEBUG
        print("[ScreenshotObserver] 🔭 FSEventStream başlatılıyor: \(fseventRoots.map(\.path))")
        #endif

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, clientCallBackInfo, numEvents, eventPaths, _, _ in
            guard let info = clientCallBackInfo else { return }
            let observer = Unmanaged<ScreenshotObserver>.fromOpaque(info).takeUnretainedValue()
            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as! [String]
            guard !paths.isEmpty else { return }

            observer.processingQueue.async {
                for path in paths {
                    let url = URL(fileURLWithPath: path)
                    let ext = url.pathExtension.lowercased()

                    if observer.validExtensions.contains(ext) {
                        #if DEBUG
                        print("[ScreenshotObserver] 🔔 FSEvent görsel dosya: \(url.lastPathComponent)")
                        #endif
                        observer.processPotentialScreenshot(url: url)
                    } else {
                        var isDir: ObjCBool = false
                        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                            observer.scanFolderDirectly(folder: url, recursive: false, maxDepth: 0)
                        }
                    }
                }
            }
        }

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.10, // 100ms ultra-low coalescing latency
            FSEventStreamCreateFlags(
                kFSEventStreamCreateFlagFileEvents |
                kFSEventStreamCreateFlagNoDefer |
                kFSEventStreamCreateFlagUseCFTypes
            )
        ) else {
            #if DEBUG
            print("[ScreenshotObserver] ❌ FSEventStreamCreate başarısız oldu!")
            #endif
            return
        }

        let fsQueue = DispatchQueue(label: "com.dynamicnotch.ssobserver.fsevents", qos: .userInitiated)
        FSEventStreamSetDispatchQueue(stream, fsQueue)
        let started = FSEventStreamStart(stream)
        self.eventStream = stream

        #if DEBUG
        if started {
            print("[ScreenshotObserver] ✅ FSEventStream başarıyla başlatıldı.")
        } else {
            print("[ScreenshotObserver] ❌ FSEventStreamStart BAŞARISIZ!")
        }
        #else
        _ = started
        #endif
    }

    private func restartFSEventStream() {
        if let stream = eventStream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            eventStream = nil
        }
        setupFSEventStream()
    }

    // MARK: - Tier 3: Directory Scan Helpers

    func scanAllWatchedFolders() {
        processingQueue.async { [weak self] in
            self?.scanAllWatchedFoldersSynchronously()
        }
    }

    private func scanAllWatchedFoldersSynchronously() {
        let primary = Self.primaryScreenshotDirectory()
        scanFolderDirectly(folder: primary, recursive: true, maxDepth: 1)

        for folder in monitoredFolders {
            scanFolderDirectly(folder: folder, recursive: false, maxDepth: 0)
        }
    }

    func scanFolderDirectly(folder: URL, recursive: Bool = false, maxDepth: Int = 0) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let now = Date()
        for file in files {
            let ext = file.pathExtension.lowercased()
            if validExtensions.contains(ext) {
                let vals = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
                let fileDate = vals?.creationDate ?? vals?.contentModificationDate ?? Date.distantPast

                if abs(now.timeIntervalSince(fileDate)) <= 120.0 {
                    processPotentialScreenshot(url: file)
                }
            } else if recursive && maxDepth > 0 {
                let vals = try? file.resourceValues(forKeys: [.isDirectoryKey])
                if vals?.isDirectory == true {
                    scanFolderDirectly(folder: file, recursive: recursive, maxDepth: maxDepth - 1)
                }
            }
        }
    }

    // MARK: - Tier 4: Unified Clipboard Screenshot Handler (Cmd+Ctrl+Shift+3/4)

    @MainActor
    private func handlePasteboardChange(_ change: SharedPasteboardChange) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }

        let types = change.types

        // 1. Files copied in Finder (Cmd+C on image or any file):
        // NEVER treat file copies as screenshots! They belong in the Clipboard History.
        if change.containsFileURLs() {
            return
        }

        // 2. Ignore web browser copies (Chrome, Safari, Firefox put HTML/URL metadata on clipboard)
        let nonScreenshotTypes: [NSPasteboard.PasteboardType] = [
            NSPasteboard.PasteboardType("public.html"),
            NSPasteboard.PasteboardType("public.url"),
            NSPasteboard.PasteboardType("public.url-name"),
            NSPasteboard.PasteboardType("Apple Web Archive pasteboard type"),
            NSPasteboard.PasteboardType("com.apple.webarchive")
        ]
        if types.contains(where: { nonScreenshotTypes.contains($0) }) {
            return
        }

        // 3. Ignore vendor app copies (Photoshop, Figma, Slack, Photos, etc.)
        let hasAppMetadata = types.contains { type in
            let r = type.rawValue
            return r.hasPrefix("com.adobe") || r.hasPrefix("com.figma") ||
                   r.hasPrefix("org.videolan") || r.hasPrefix("com.tinyspeck") ||
                   r.hasPrefix("com.apple.Photos")
        }
        if hasAppMetadata {
            return
        }

        // 4. Must contain image data
        guard types.contains(.png) || types.contains(.tiff) else { return }

        // 5. To be a true screenshot taken to clipboard (Cmd+Ctrl+Shift+3 or Cmd+Ctrl+Shift+4):
        // Either screencaptureui was active in the last 4 seconds,
        // OR the pasteboard contains strictly native screencapture output (typically only public.tiff/png).
        let screencaptureuiWasRecent = isScreencaptureUIRecentlyActive(within: 4.0)

        if !screencaptureuiWasRecent {
            // macOS Cmd+Ctrl+Shift+3 produces only public.tiff / public.png without rich application types
            if types.count > 4 {
                return
            }
        }

        // Reuse already-captured pasteboard payload cleanly off main thread
        let payload = change.readImagePayload()
        guard payload.pngData != nil || payload.tiffData != nil || payload.fallbackImage != nil else { return }

        scheduleClipboardScreenshotPublish(
            pngData: payload.pngData,
            tiffData: payload.tiffData,
            fallbackImage: payload.fallbackImage
        )
    }

    private func scheduleClipboardScreenshotPublish(pngData: Data?, tiffData: Data?, fallbackImage: NSImage?) {
        processingQueue.async { [weak self] in
            self?.publishClipboardScreenshot(pngData: pngData, tiffData: tiffData, fallbackImage: fallbackImage)
        }
    }

    private func publishClipboardScreenshot(pngData: Data?, tiffData: Data?, fallbackImage: NSImage?) {
        let encodedPNG = pngData ?? ClipboardObserver.encodePNGData(from: tiffData, fallbackImage: fallbackImage)
        let writeData = encodedPNG ?? tiffData
        let ext = encodedPNG != nil ? "png" : "tiff"

        guard let thumbnail = ClipboardObserver.makePreviewThumbnail(
            data: encodedPNG ?? tiffData,
            fallbackImage: fallbackImage,
            maxPixelSize: 512
        ) ?? (fallbackImage.map { createThumbnail(from: $0, maxDimension: 512) }) else {
            return
        }

        // Save compressed bytes directly to temp directory so AirDrop / WhatsApp / Preview have a valid fileURL
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Screenshot_Clipboard_\(UUID().uuidString).\(ext)")
        if let writeData {
            try? writeData.write(to: tempURL, options: .atomic)
        }

        #if DEBUG
        print("[ScreenshotObserver] 📋 Panoya ekran görüntüsü alındı (Gerçek Screenshot kısayolu)!")
        #endif
        let item = ScreenshotItem(fileURL: tempURL, thumbnail: thumbnail, createdAt: Date())

        DispatchQueue.main.async { [weak self] in
            self?.screenshotEvent = item
        }
    }

    // MARK: - Monitoring Teardown

    private func stopWatching() {
        if let stream = eventStream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            eventStream = nil
        }

        let center = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers {
            center.removeObserver(obs)
        }
        workspaceObservers.removeAll()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Screenshot Verification

    private func isScreenshotFile(url: URL) -> Bool {
        // 1. If screencaptureui was recently active (within 5 seconds), this file was generated by it!
        if isScreencaptureUIRecentlyActive(within: 5.0) {
            return true
        }

        // 2. Check macOS extended attribute kMDItemIsScreenCapture
        let attrSize = getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0)
        if attrSize > 0 {
            return true
        }

        // 3. Check filename pattern against macOS localized screenshot prefixes
        let filename = url.lastPathComponent.lowercased()
        let prefixes = [
            "ekran resmi", "ekran görüntüsü", "ekran kaydı",
            "screen shot", "screenshot", "screen recording",
            "capture d’écran", "capture d'ecran",
            "bildschirmfoto", "captura de pantalla",
            "istantanea", "schermafbeelding",
            "captura de ecrã", "captura de ecra",
            "снимок экрана", "スクリーンショット", "스크린샷", "屏幕截图"
        ]

        if let customPrefix = cachedCustomScreenshotName, !customPrefix.isEmpty {
            if filename.hasPrefix(customPrefix) {
                return true
            }
        }

        for prefix in prefixes {
            if filename.hasPrefix(prefix) {
                return true
            }
        }

        return false
    }

    // MARK: - Screenshot Processing Pipeline

    func processPotentialScreenshot(url: URL, retryCount: Int = 0) {
        let path = url.standardizedFileURL.path
        let ext = url.pathExtension.lowercased()

        // 1. Extension filter
        guard validExtensions.contains(ext) else { return }

        // 2. Skip hidden or temporary partial files
        let filename = url.lastPathComponent
        guard !filename.hasPrefix(".") else { return }

        // 3. Deduplication check
        guard !isHandled(path) else { return }

        // 4. Verify that this file is an actual screenshot (not an arbitrary photo, download, or copied image)
        guard isScreenshotFile(url: url) else { return }

        // 5. Check file existence & readiness
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue else {
            return
        }

        // 5. Check file size
        let fileSize: Int64 = {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
               let size = attrs[.size] as? Int64 {
                return size
            }
            if let vals = try? url.resourceValues(forKeys: [.fileSizeKey]),
               let size = vals.fileSize {
                return Int64(size)
            }
            return 0
        }()

        if fileSize < 100 {
            // File is still being flushed by macOS screencapture daemon
            if retryCount < 15 {
                processingQueue.asyncAfter(deadline: .now() + 0.20) { [weak self] in
                    self?.processPotentialScreenshot(url: url, retryCount: retryCount + 1)
                }
            }
            return
        }

        // 6. Timestamp check (within 120 seconds)
        let now = Date()
        let fileDate: Date = {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: path) {
                return (attrs[.creationDate] as? Date) ?? (attrs[.modificationDate] as? Date) ?? now
            }
            let vals = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            return vals?.creationDate ?? vals?.contentModificationDate ?? now
        }()

        guard abs(now.timeIntervalSince(fileDate)) <= 120.0 else {
            return
        }

        // Mark handled atomically right before decoding to prevent TOCTOU duplicate alerts
        guard tryMarkHandled(path) else { return }
        #if DEBUG
        print("[ScreenshotObserver] 📸 Yeni ekran görüntüsü algılandı: \(filename) (\(fileSize) byte)")
        #endif

        // Downsample and publish off Main Thread (zero full-res Retina decode)
        processingQueue.async { [weak self] in
            self?.loadAndPublish(url: url, attempt: 0)
        }
    }

    private func loadAndPublish(url: URL, attempt: Int) {
        guard let thumbnail = ClipboardObserver.makePreviewThumbnail(url: url, maxPixelSize: 512) else {
            if attempt < 10 {
                processingQueue.asyncAfter(deadline: .now() + 0.20) { [weak self] in
                    self?.loadAndPublish(url: url, attempt: attempt + 1)
                }
            } else {
                #if DEBUG
                print("[ScreenshotObserver] ❌ Görsel açılamadı: \(url.lastPathComponent)")
                #endif
            }
            return
        }

        let item = ScreenshotItem(fileURL: url, thumbnail: thumbnail, createdAt: Date())

        #if DEBUG
        print("[ScreenshotObserver] 🎉 Ekran görüntüsü bildirim olarak yayınlanıyor: \(url.lastPathComponent)")
        #endif

        DispatchQueue.main.async { [weak self] in
            self?.screenshotEvent = item
        }
    }

    // MARK: - Thumbnail Generation

    private func createThumbnail(from image: NSImage, maxDimension: CGFloat) -> NSImage {
        if let cgThumb = ClipboardObserver.makePreviewThumbnail(
            fallbackImage: image,
            maxPixelSize: max(1, Int(maxDimension.rounded()))
        ) {
            return cgThumb
        }
        return image
    }

    // MARK: - Share Actions

    func shareViaAirDrop(for item: ScreenshotItem) {
        if let service = NSSharingService(named: .sendViaAirDrop) {
            service.perform(withItems: [item.fileURL])
        } else {
            openUniversalSharePicker(for: item, relativeTo: nil)
        }
    }

    @MainActor
    func shareViaWhatsApp(for item: ScreenshotItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([item.fileURL as NSURL])
        PasteboardMonitorService.shared.ignoreChangeCount(pb.changeCount, for: pasteboardSubscriberID)

        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "net.whatsapp.WhatsApp") {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
        } else if let deeplink = URL(string: "whatsapp://") {
            NSWorkspace.shared.open(deeplink)
        } else {
            openUniversalSharePicker(for: item, relativeTo: nil)
        }
    }

    func openUniversalSharePicker(
        for item: ScreenshotItem,
        relativeTo view: NSView? = nil,
        notchBottomY: CGFloat = 0,
        onServiceChosen: (() -> Void)? = nil
    ) {
        let picker = NSSharingServicePicker(items: [item.fileURL])
        let delegate = SharePickerDelegate(onServiceChosen: onServiceChosen)
        self.activeSharePickerDelegate = delegate
        picker.delegate = delegate

        if let v = view, let contentView = v.window?.contentView {
            // Convert button rect into window contentView coordinate space
            let buttonRectInContentView = contentView.convert(v.bounds, from: v)
            
            // X: Horizontally aligned with the button (arrow centered on button's midX)
            // Y: Vertically right where the Dynamic Notch expanded pill border ends
            let borderY: CGFloat = notchBottomY > 0 ? notchBottomY : (buttonRectInContentView.maxY + 32.0)
            let anchorY: CGFloat = contentView.isFlipped ? (borderY - 1.0) : (contentView.bounds.height - borderY)
            let anchorRect = CGRect(
                x: buttonRectInContentView.origin.x,
                y: anchorY,
                width: buttonRectInContentView.width,
                height: 1.0
            )
            let edge: NSRectEdge = contentView.isFlipped ? .maxY : .minY
            picker.show(relativeTo: anchorRect, of: contentView, preferredEdge: edge)
        } else if let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible }),
                  let contentView = window.contentView {
            let buttonX = contentView.bounds.midX + 27
            let borderY: CGFloat = notchBottomY > 0 ? notchBottomY : 272.0
            let anchorY: CGFloat = contentView.isFlipped ? (borderY - 1.0) : (contentView.bounds.height - borderY)
            let buttonRect = CGRect(x: buttonX, y: anchorY, width: 38.0, height: 1.0)
            let edge: NSRectEdge = contentView.isFlipped ? .maxY : .minY
            picker.show(relativeTo: buttonRect, of: contentView, preferredEdge: edge)
        }
    }

    func openInPreview(for item: ScreenshotItem) {
        NSWorkspace.shared.open(item.fileURL)
    }

    @MainActor
    func copyToClipboard(for item: ScreenshotItem) {
        let pb = NSPasteboard.general
        pb.clearContents()

        var objectsToCopy: [NSPasteboardWriting] = []
        if let image = NSImage(contentsOf: item.fileURL) {
            objectsToCopy.append(image)
        }
        objectsToCopy.append(item.fileURL as NSURL)

        pb.writeObjects(objectsToCopy)
        PasteboardMonitorService.shared.ignoreChangeCount(pb.changeCount, for: pasteboardSubscriberID)
    }

    // MARK: - Simulation

    func simulateScreenshot() {
        #if DEBUG
        print("[ScreenshotObserver] 🎭 Simülasyon başlatılıyor...")
        #endif

        // Look for existing real screenshots in primary directory and monitored folders
        var candidateFolders = [Self.primaryScreenshotDirectory()]
        candidateFolders.append(contentsOf: monitoredFolders)

        for folder in candidateFolders {
            if let files = try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) {
                let imageFiles = files
                    .filter { validExtensions.contains($0.pathExtension.lowercased()) }
                    .sorted {
                        let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.distantPast
                        let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.distantPast
                        return d1 > d2
                    }

                if let latest = imageFiles.first,
                   let thumb = ClipboardObserver.makePreviewThumbnail(url: latest, maxPixelSize: 512) {
                    let item = ScreenshotItem(fileURL: latest, thumbnail: thumb, createdAt: Date())
                    #if DEBUG
                    print("[ScreenshotObserver] 🎭 Gerçek dosya ile simüle ediliyor: \(latest.lastPathComponent)")
                    #endif
                    DispatchQueue.main.async { [weak self] in self?.screenshotEvent = item }
                    return
                }
            }
        }

        // Synthetic image fallback via offscreen CGContext (zero lockFocus)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("DynamicNotch_MockSS_\(UUID().uuidString).png")
        let width = 320
        let height = 200
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        let colors = [
            CGColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1),
            CGColor(red: 0.6, green: 0.1, blue: 0.9, alpha: 1)
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ("DynamicNotch 📸" as NSString).draw(
            at: NSPoint(x: 60, y: 85),
            withAttributes: [
                .font: NSFont.boldSystemFont(ofSize: 20),
                .foregroundColor: NSColor.white
            ]
        )
        NSGraphicsContext.restoreGraphicsState()

        guard let cgImage = ctx.makeImage() else { return }
        let mockImage = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))

        if let png = ClipboardObserver.encodePNGData(fallbackImage: mockImage) {
            try? png.write(to: tempURL, options: .atomic)
        }

        #if DEBUG
        print("[ScreenshotObserver] 🎭 Sentetik görsel ile simüle ediliyor.")
        #endif
        let item = ScreenshotItem(fileURL: tempURL, thumbnail: mockImage, createdAt: Date())
        DispatchQueue.main.async { [weak self] in self?.screenshotEvent = item }
    }

    // MARK: - Privacy Settings Helper

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Share Picker Delegate

private final class SharePickerDelegate: NSObject, NSSharingServicePickerDelegate {
    private let onServiceChosen: (() -> Void)?

    init(onServiceChosen: (() -> Void)?) {
        self.onServiceChosen = onServiceChosen
        super.init()
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service != nil {
            DispatchQueue.main.async { [weak self] in
                self?.onServiceChosen?()
            }
        }
    }
}

