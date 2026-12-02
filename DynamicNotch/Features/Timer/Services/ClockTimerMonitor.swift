// ClockTimerMonitor.swift
// DynamicNotch / Features / Timer / Services
//
// Continuous real-time monitor for macOS Clock.app / MobileTimer daemon.
// Uses a 3-tier hybrid strategy:
// 1. Unified Logging Stream (`/usr/bin/log stream` for com.apple.mobiletimer.logging)
// 2. FileSystemObjectSource on ~/Library/Preferences/com.apple.mobiletimerd.plist
// 3. Accessibility menu bar sampling fallback when process stream is restricted
// Includes snapshot stabilization to eliminate jitter, duplicate ticks, and clock drift.

import Foundation
import AppKit
#if canImport(ApplicationServices)
import ApplicationServices
#endif
import OSLog

final class ClockTimerMonitor: ClockTimerMonitoring {
    var onSnapshotChange: ((ClockTimerSnapshot?) -> Void)?

    private let logger = Logger(subsystem: "com.dynamicnotch.app", category: "ClockTimerMonitor")
    private let metadataDomain: CFString
    private let metadataFilePath: String
    private let fallbackPollInterval: TimeInterval
    private let dateProvider: () -> Date
    private let queue: DispatchQueue

    private var preferencesTimer: PreferencesTimer?
    private var trackedTimerID: String?
    private var preferredTitle: String?
    private var preferredDuration: TimeInterval?
    private var totalDurationHint: TimeInterval?
    private var currentRemaining: TimeInterval?
    private var currentPausedState = false
    private var lastPublishedSnapshot: ClockTimerSnapshot?

    private static let queueSpecificKey = DispatchSpecificKey<UInt8>()
    private static let maxLogBufferBytes = 65_536
    private static let logRestartBackoffSeconds: [TimeInterval] = [2, 5, 15, 30]

    private var logProcess: Process?
    private var logPipe: Pipe?
    private var logBuffer = Data()
    private var logRestartWorkItem: DispatchWorkItem?
    private var completionClearWorkItem: DispatchWorkItem?
    private var preferencesReloadWorkItem: DispatchWorkItem?
    private var fileReattachWorkItem: DispatchWorkItem?
    private var idleShutdownWorkItem: DispatchWorkItem?

    private var isMonitoringActive = false
    private var fileMonitor: DispatchSourceFileSystemObject?
    private var activePreferencesPollTimer: DispatchSourceTimer?
    private var darwinObserverTokens: [CFNotificationName] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var accessibilityTicker: DispatchSourceTimer?
    private var didWarnAboutAccessibility = false
    private var regexCache: [String: NSRegularExpression] = [:]
    private var logRestartAttempts = 0
    private var logStartTimestamp: Date = .distantPast

    #if canImport(ApplicationServices)
    private var menuBarTimerItem: AXUIElement?
    private var lastMenuBarScanTime: Date = .distantPast
    private static let numericCountdownRegex = try? NSRegularExpression(pattern: "[0-9]+(?::[0-9]{2}){0,2}")
    private static let unitCountdownRegex = try? NSRegularExpression(pattern: "([0-9]+)([hms])")
    #endif

    init(
        metadataDomain: CFString = "com.apple.mobiletimerd" as CFString,
        metadataFilePath: String = (NSHomeDirectory() as NSString)
            .appendingPathComponent("Library/Preferences/com.apple.mobiletimerd.plist"),
        fallbackPollInterval: TimeInterval = 1,
        dateProvider: @escaping () -> Date = Date.init,
        queue: DispatchQueue = DispatchQueue(
            label: "com.dynamicnotch.clock-timer-monitor",
            qos: .utility
        )
    ) {
        self.metadataDomain = metadataDomain
        self.metadataFilePath = metadataFilePath
        self.fallbackPollInterval = fallbackPollInterval
        self.dateProvider = dateProvider
        self.queue = queue
        self.queue.setSpecific(key: Self.queueSpecificKey, value: 1)
    }

    deinit {
        if DispatchQueue.getSpecific(key: Self.queueSpecificKey) != nil {
            teardown(clearSnapshot: false)
        } else {
            queue.sync {
                teardown(clearSnapshot: false)
            }
        }
    }

    func startMonitoring() {
        queue.async { [weak self] in
            guard let self, !self.isMonitoringActive else { return }

            self.isMonitoringActive = true
            self.logRestartAttempts = 0

            self.startDarwinNotifications()
            self.attachFileMonitorIfPossible()
            self.startWorkspaceObservers()
            self.reloadPreferencesTimer()
            self.syncActiveMonitoringMode()
        }
    }

    func stopMonitoring() {
        queue.async { [weak self] in
            self?.teardown(clearSnapshot: false)
        }
    }

    func stopMonitoringSynchronously() {
        if DispatchQueue.getSpecific(key: Self.queueSpecificKey) != nil {
            teardown(clearSnapshot: false)
        } else {
            queue.sync {
                teardown(clearSnapshot: false)
            }
        }
    }
}

private extension ClockTimerMonitor {
    struct PreferencesTimer: Equatable {
        enum State: Int {
            case unknown = 0
            case stopped = 1
            case paused = 2
            case running = 3
            case fired = 4

            var isActive: Bool {
                self == .running || self == .paused
            }
        }

        let identifier: String
        let title: String
        let duration: TimeInterval
        let state: State
        let lastModified: Date?
    }

    struct LoggedTimerSummary {
        let identifier: String
        let state: PreferencesTimer.State?
        let title: String?
        let duration: TimeInterval?
    }

    #if canImport(ApplicationServices)
    struct MenuBarTimerSample {
        let remaining: TimeInterval
        let isPaused: Bool
    }
    #endif

    var isMonitoring: Bool {
        isMonitoringActive
    }

    var hasActiveTimer: Bool {
        (preferencesTimer?.state.isActive == true) || (trackedTimerID != nil)
    }

    func teardown(clearSnapshot: Bool) {
        isMonitoringActive = false

        preferencesReloadWorkItem?.cancel()
        preferencesReloadWorkItem = nil
        fileReattachWorkItem?.cancel()
        fileReattachWorkItem = nil
        idleShutdownWorkItem?.cancel()
        idleShutdownWorkItem = nil
        logRestartWorkItem?.cancel()
        logRestartWorkItem = nil
        completionClearWorkItem?.cancel()
        completionClearWorkItem = nil

        stopLogStream()
        stopActivePreferencesPoll()
        stopAccessibilityFallback()
        stopFileMonitor()
        stopDarwinNotifications()
        stopWorkspaceObservers()

        #if canImport(ApplicationServices)
        menuBarTimerItem = nil
        lastMenuBarScanTime = .distantPast
        #endif

        preferencesTimer = nil
        trackedTimerID = nil
        preferredTitle = nil
        preferredDuration = nil
        totalDurationHint = nil
        currentRemaining = nil
        currentPausedState = false
        logRestartAttempts = 0

        if clearSnapshot {
            publish(snapshot: nil)
        }
    }

    func attachFileMonitorIfPossible() {
        guard fileMonitor == nil else { return }

        let descriptor = open(metadataFilePath, O_EVTONLY)
        guard descriptor != -1 else {
            logger.debug("Timer preferences file is not available at \(self.metadataFilePath, privacy: .public)")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .extend, .rename, .delete, .revoke, .attrib],
            queue: queue
        )

        source.setEventHandler { [weak self] in
            guard let self else { return }
            let flags = source.data
            if !flags.intersection([.delete, .rename, .revoke]).isEmpty {
                self.handleFileMonitorInvalidated()
            }
            self.scheduleDebouncedPreferencesReload()
        }

        source.setCancelHandler {
            close(descriptor)
        }

        source.resume()
        fileMonitor = source
    }

    func stopFileMonitor() {
        guard let monitor = fileMonitor else { return }
        fileMonitor = nil
        monitor.setEventHandler {}
        monitor.cancel()
    }

    func handleFileMonitorInvalidated() {
        stopFileMonitor()
        fileReattachWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.fileReattachWorkItem = nil
            guard self.isMonitoringActive else { return }
            self.attachFileMonitorIfPossible()
            self.reloadPreferencesTimer()
        }
        fileReattachWorkItem = workItem
        queue.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    func scheduleDebouncedPreferencesReload(delay: TimeInterval = 0.12) {
        preferencesReloadWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.preferencesReloadWorkItem = nil
            guard self.isMonitoringActive else { return }
            self.reloadPreferencesTimer()
        }
        preferencesReloadWorkItem = workItem
        queue.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    func startWorkspaceObservers() {
        guard workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter

        let launchObs = center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.clock" else { return }
            self?.queue.async { [weak self] in
                guard let self, self.isMonitoringActive else { return }
                self.logRestartAttempts = 0
                self.reloadPreferencesTimer()
                self.syncActiveMonitoringMode()
            }
        }

        let terminateObs = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.clock" else { return }
            self?.queue.async { [weak self] in
                guard let self, self.isMonitoringActive else { return }
                self.reloadPreferencesTimer()
                self.syncActiveMonitoringMode()
            }
        }

        workspaceObservers.append(contentsOf: [launchObs, terminateObs])
    }

    func stopWorkspaceObservers() {
        guard !workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    func isClockAppRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.clock").isEmpty
    }

    func syncActiveMonitoringMode() {
        guard isMonitoringActive else { return }

        let shouldBeActive = hasActiveTimer || isClockAppRunning()
        if shouldBeActive {
            idleShutdownWorkItem?.cancel()
            idleShutdownWorkItem = nil

            if logProcess == nil && logRestartWorkItem == nil && logRestartAttempts < Self.logRestartBackoffSeconds.count {
                let started = startLogStream()
                if started {
                    stopAccessibilityFallback()
                    stopActivePreferencesPoll()
                } else {
                    #if canImport(ApplicationServices)
                    if AXIsProcessTrusted() {
                        startAccessibilityFallbackIfPossible()
                    } else {
                        postAccessibilityWarningIfNeeded()
                    }
                    #endif
                    if hasActiveTimer {
                        startActivePreferencesPollIfNeeded()
                    }
                }
            } else if logProcess == nil {
                if hasActiveTimer {
                    startActivePreferencesPollIfNeeded()
                }
                #if canImport(ApplicationServices)
                if accessibilityTicker == nil && AXIsProcessTrusted() {
                    startAccessibilityFallbackIfPossible()
                }
                #endif
            }
        } else {
            logRestartWorkItem?.cancel()
            logRestartWorkItem = nil
            stopActivePreferencesPoll()
            stopAccessibilityFallback()

            if logProcess != nil && idleShutdownWorkItem == nil {
                let item = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.idleShutdownWorkItem = nil
                    guard self.isMonitoringActive, !(self.hasActiveTimer || self.isClockAppRunning()) else { return }
                    self.stopLogStream()
                    self.logRestartAttempts = 0
                }
                idleShutdownWorkItem = item
                queue.asyncAfter(deadline: .now() + 5.0, execute: item)
            }
        }
    }

    func startDarwinNotifications() {
        guard darwinObserverTokens.isEmpty else { return }

        let darwinNotifications = [
            "MTTimerManagerTimersChanged",
            "MTTimerManagerStateReset",
            "MTTimerManagerTimerFired",
            "com.apple.mobiletimerd.timer-changed",
            "com.apple.mobiletimer.timer-changed"
        ]

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observerPtr = Unmanaged.passUnretained(self).toOpaque()

        for name in darwinNotifications {
            let cfName = CFNotificationName(rawValue: name as CFString)
            darwinObserverTokens.append(cfName)
            CFNotificationCenterAddObserver(
                center,
                observerPtr,
                { _, observer, _, _, _ in
                    guard let observer = observer else { return }
                    let instance = Unmanaged<ClockTimerMonitor>.fromOpaque(observer).takeUnretainedValue()
                    instance.queue.async { [weak instance] in
                        instance?.scheduleDebouncedPreferencesReload()
                    }
                },
                cfName.rawValue,
                nil,
                .deliverImmediately
            )
        }
    }

    func stopDarwinNotifications() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observerPtr = Unmanaged.passUnretained(self).toOpaque()

        for cfName in darwinObserverTokens {
            CFNotificationCenterRemoveObserver(center, observerPtr, cfName, nil)
        }
        darwinObserverTokens.removeAll()
    }

    func startActivePreferencesPollIfNeeded() {
        guard activePreferencesPollTimer == nil else { return }
        guard hasActiveTimer && logProcess == nil else { return }

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(2), repeating: .seconds(2), leeway: .milliseconds(400))
        timer.setEventHandler { [weak self] in
            self?.reloadPreferencesTimer()
        }
        timer.resume()
        activePreferencesPollTimer = timer
    }

    func stopActivePreferencesPoll() {
        activePreferencesPollTimer?.setEventHandler {}
        activePreferencesPollTimer?.cancel()
        activePreferencesPollTimer = nil
    }

    @discardableResult
    func startLogStream() -> Bool {
        if let logProcess, logProcess.isRunning {
            return true
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "stream",
            "--style",
            "ndjson",
            "--predicate",
            "subsystem == \"com.apple.mobiletimer.logging\"",
            "--level",
            "debug"
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let outputPipe = Pipe()
        process.standardOutput = outputPipe

        outputPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }

            self?.queue.async { [weak self] in
                self?.consumeLogData(data)
            }
        }

        process.terminationHandler = { [weak self] _ in
            self?.queue.async { [weak self] in
                self?.handleLogStreamTermination()
            }
        }

        do {
            try process.run()
            logPipe = outputPipe
            logProcess = process
            logStartTimestamp = dateProvider()
            logBuffer.removeAll(keepingCapacity: false)
            stopAccessibilityFallback()
            stopActivePreferencesPoll()
            logger.debug("Started Clock log stream with pid \(process.processIdentifier, privacy: .public)")
            return true
        } catch {
            outputPipe.fileHandleForReading.readabilityHandler = nil
            logPipe = nil
            logger.error("Failed to start Clock log stream: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func stopLogStream() {
        logRestartWorkItem?.cancel()
        logRestartWorkItem = nil

        logPipe?.fileHandleForReading.readabilityHandler = nil
        logPipe?.fileHandleForReading.closeFile()
        logPipe = nil

        if let logProcess {
            logProcess.terminationHandler = nil
            if logProcess.isRunning {
                logProcess.terminate()
            }
        }

        logProcess = nil
        logBuffer.removeAll(keepingCapacity: false)
    }

    func handleLogStreamTermination() {
        logPipe?.fileHandleForReading.readabilityHandler = nil
        logPipe?.fileHandleForReading.closeFile()
        logPipe = nil
        logProcess = nil
        logBuffer.removeAll(keepingCapacity: false)

        if dateProvider().timeIntervalSince(logStartTimestamp) > 30.0 {
            logRestartAttempts = 0
        }

        guard isMonitoringActive, (hasActiveTimer || isClockAppRunning()) else {
            return
        }

        startAccessibilityFallbackIfPossible()
        if hasActiveTimer {
            startActivePreferencesPollIfNeeded()
        }
        if logRestartAttempts < Self.logRestartBackoffSeconds.count {
            scheduleLogRestart()
        }
    }

    func scheduleLogRestart() {
        logRestartWorkItem?.cancel()
        guard logRestartAttempts < Self.logRestartBackoffSeconds.count else {
            logRestartWorkItem = nil
            return
        }

        let delay = Self.logRestartBackoffSeconds[logRestartAttempts]
        logRestartAttempts += 1

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.logRestartWorkItem = nil
            guard self.isMonitoringActive, (self.hasActiveTimer || self.isClockAppRunning()) else { return }

            let logStarted = self.startLogStream()
            if !logStarted {
                self.startAccessibilityFallbackIfPossible()
                if self.hasActiveTimer {
                    self.startActivePreferencesPollIfNeeded()
                }
            }
        }

        logRestartWorkItem = workItem
        queue.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    func consumeLogData(_ data: Data) {
        logBuffer.append(data)
        if logBuffer.count > Self.maxLogBufferBytes {
            let overflow = logBuffer.count - Self.maxLogBufferBytes
            logBuffer.removeFirst(overflow)
        }

        var cursor = logBuffer.startIndex
        while let newlineIndex = logBuffer[cursor...].firstIndex(of: 0x0A) {
            let line = Data(logBuffer[cursor..<newlineIndex])
            cursor = logBuffer.index(after: newlineIndex)

            guard !line.isEmpty else { continue }
            processLogLine(line)
        }

        if cursor > logBuffer.startIndex {
            logBuffer.removeSubrange(..<cursor)
        }
    }

    func processLogLine(_ line: Data) {
        guard
            let payload = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
            let message = payload["eventMessage"] as? String,
            !message.isEmpty
        else {
            return
        }

        processLogMessage(message)
    }

    func processLogMessage(_ message: String) {
        if message.contains("scheduled timers:") {
            applyScheduledTimersMessage(message)
        }

        if message.contains("started timer:") {
            applyStartedTimerMessage(message)
        }

        if message.contains("next timer changed:") {
            applyNextTimerChangedMessage(message)
        }

        if message.contains("Timer will fire") {
            applyWillFireMessage(message)
        }

        if message.contains("remainingTime:") {
            applyRemainingTimeMessage(message)
        }

        if message.contains("Timer stopped") {
            handleTimerStoppedMessage()
        }
    }

    func applyScheduledTimersMessage(_ message: String) {
        let timers = parseLoggedTimers(from: message)
        guard !timers.isEmpty else { return }

        let trackedID = trackedTimerID?.uppercased()
        let selectedTimer: LoggedTimerSummary?

        if let trackedID {
            selectedTimer = timers.first(where: { $0.identifier == trackedID }) ??
                timers.first(where: { $0.state?.isActive == true })
        } else {
            selectedTimer = timers.first(where: { $0.state?.isActive == true }) ??
                timers.first(where: { $0.state == .fired })
        }

        guard let selectedTimer else { return }

        if trackedID == nil || trackedID != selectedTimer.identifier {
            beginTracking(timerID: selectedTimer.identifier)
        }

        if let title = selectedTimer.title?.trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty,
           title != "(null)" {
            preferredTitle = title
        }

        if let duration = selectedTimer.duration, duration > 0 {
            preferredDuration = max(preferredDuration ?? 0, duration)
            totalDurationHint = max(totalDurationHint ?? 0, duration)
        }

        guard let state = selectedTimer.state else { return }

        switch state {
        case .paused:
            let rem = currentRemaining ?? selectedTimer.duration ?? 60
            applyLogDrivenUpdate(remaining: rem, paused: true)

        case .running:
            let rem = currentRemaining ?? selectedTimer.duration ?? 60
            applyLogDrivenUpdate(remaining: rem, paused: false)

        case .fired:
            applyLogDrivenUpdate(remaining: 0, paused: false)

        case .stopped:
            if completionClearWorkItem == nil {
                handleTimerStoppedMessage()
            }

        case .unknown:
            break
        }
    }

    func applyStartedTimerMessage(_ message: String) {
        guard let identifier = firstMatch(pattern: "started timer:\\s*([A-Fa-f0-9\\-]+)", in: message) else {
            return
        }

        beginTracking(timerID: identifier)
        reloadPreferencesTimer()
    }

    func applyNextTimerChangedMessage(_ message: String) {
        guard let token = firstMatch(pattern: "next timer changed:\\s*([^\n]+)", in: message) else {
            return
        }

        let cleanedToken = token.trimmingCharacters(in: CharacterSet(charactersIn: " <>"))
        guard !cleanedToken.isEmpty else { return }

        if cleanedToken.lowercased().contains("null") {
            if preferencesTimer?.state.isActive != true {
                clearTrackedTimer()
            }
            return
        }

        beginTracking(timerID: cleanedToken)
    }

    func applyWillFireMessage(_ message: String) {
        guard let minutesToken = firstMatch(pattern: "Timer will fire\\s+([0-9.]+)\\s+minutes?", in: message),
              let minutes = Double(minutesToken) else {
            return
        }

        if trackedTimerID == nil, let identifier = preferencesTimer?.identifier {
            beginTracking(timerID: identifier)
        }

        applyLogDrivenUpdate(remaining: minutes * 60, paused: currentPausedState)
    }

    func applyRemainingTimeMessage(_ message: String) {
        guard let remainingToken = firstMatch(pattern: "remainingTime:\\s*([-0-9.]+)", in: message),
              let remaining = Double(remainingToken) else {
            return
        }

        if trackedTimerID == nil, let identifier = preferencesTimer?.identifier {
            beginTracking(timerID: identifier)
        }

        applyLogDrivenUpdate(remaining: remaining, paused: currentPausedState)
    }

    func handleTimerStoppedMessage() {
        guard trackedTimerID != nil else { return }
        guard completionClearWorkItem == nil else { return }
        clearTrackedTimer()
    }

    func applyLogDrivenUpdate(remaining: TimeInterval, paused: Bool) {
        if trackedTimerID == nil {
            trackedTimerID = preferencesTimer?.identifier ?? UUID().uuidString
        }
        recordRemaining(remaining, paused: paused)
    }

    func recordRemaining(_ remaining: TimeInterval, paused: Bool) {
        let resolvedRemaining = max(0, remaining.rounded())
        var resolvedPaused = paused

        if let previousRemaining = currentRemaining,
           paused,
           (previousRemaining - resolvedRemaining) > 0.75 {
            resolvedPaused = false
        }

        if preferencesTimer?.state == .running {
            resolvedPaused = false
        } else if preferencesTimer?.state == .paused {
            resolvedPaused = true
        }

        currentRemaining = resolvedRemaining
        currentPausedState = resolvedPaused

        if resolvedRemaining <= 0 {
            publishCurrentSnapshot()
            scheduleCompletionClear()
            return
        }

        cancelCompletionClear()
        publishCurrentSnapshot()
    }

    func publishCurrentSnapshot() {
        guard let currentRemaining else {
            publish(snapshot: nil)
            return
        }

        let title = resolvedTitle()
        let identifier = trackedTimerID ?? preferencesTimer?.identifier ?? "com.apple.mobiletimer.default"
        let duration = resolvedDuration(for: currentRemaining)
        let now = dateProvider()
        let candidate = makeSnapshot(
            identifier: identifier,
            title: title,
            duration: duration,
            remaining: currentRemaining,
            isPaused: currentPausedState,
            now: now
        )

        publish(snapshot: stabilizedSnapshot(for: candidate, now: now))
    }

    func resolvedTitle() -> String {
        let candidates = [
            preferredTitle,
            preferencesTimer?.title
        ]

        for candidate in candidates {
            let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                return trimmed
            }
        }

        return "Timer"
    }

    func resolvedDuration(for remaining: TimeInterval) -> TimeInterval {
        let candidates = [
            totalDurationHint,
            preferredDuration,
            preferencesTimer?.duration,
            remaining
        ]

        let resolved = candidates.compactMap { $0 }.reduce(0, max)
        totalDurationHint = max(totalDurationHint ?? 0, resolved, remaining)
        return max(1, resolved)
    }

    func makeSnapshot(
        identifier: String,
        title: String,
        duration: TimeInterval,
        remaining: TimeInterval,
        isPaused: Bool,
        now: Date
    ) -> ClockTimerSnapshot {
        let roundedRemaining = max(0, remaining.rounded())
        let endDate = now.addingTimeInterval(roundedRemaining)

        return snapshot(
            identifier: identifier,
            title: title,
            duration: duration,
            endDate: endDate,
            isPaused: isPaused,
            pausedRemaining: isPaused ? roundedRemaining : nil
        )
    }

    func snapshot(
        identifier: String,
        title: String,
        duration: TimeInterval,
        endDate: Date,
        isPaused: Bool,
        pausedRemaining: TimeInterval?
    ) -> ClockTimerSnapshot {
        let roundedDuration = max(1, duration.rounded())
        let roundedPausedRemaining = pausedRemaining.map { max(0, $0.rounded()) }
        let fingerprint: String

        if isPaused {
            fingerprint = [
                identifier,
                title,
                "paused",
                String(Int((roundedPausedRemaining ?? 0).rounded())),
                String(Int(roundedDuration))
            ].joined(separator: "|")
        } else {
            fingerprint = [
                identifier,
                title,
                "running",
                String(Int(endDate.timeIntervalSince1970.rounded())),
                String(Int(roundedDuration))
            ].joined(separator: "|")
        }

        return ClockTimerSnapshot(
            identifier: identifier,
            title: title,
            duration: roundedDuration,
            endDate: endDate,
            isPaused: isPaused,
            pausedRemaining: roundedPausedRemaining,
            fingerprint: fingerprint
        )
    }

    func stabilizedSnapshot(for snapshot: ClockTimerSnapshot, now: Date) -> ClockTimerSnapshot {
        guard let lastPublishedSnapshot else {
            return snapshot
        }

        guard
            lastPublishedSnapshot.identifier == snapshot.identifier,
            lastPublishedSnapshot.title == snapshot.title
        else {
            return snapshot
        }

        if snapshot.isPaused {
            let previousRemaining = lastPublishedSnapshot.pausedRemaining ?? lastPublishedSnapshot.remainingTime(at: now)
            let currentRemaining = snapshot.pausedRemaining ?? snapshot.remainingTime(at: now)

            guard lastPublishedSnapshot.isPaused, abs(previousRemaining - currentRemaining) <= 1 else {
                return snapshot
            }

            return self.snapshot(
                identifier: snapshot.identifier,
                title: snapshot.title,
                duration: max(lastPublishedSnapshot.duration, snapshot.duration, currentRemaining),
                endDate: lastPublishedSnapshot.endDate,
                isPaused: true,
                pausedRemaining: previousRemaining
            )
        }

        guard
            !lastPublishedSnapshot.isPaused,
            abs(lastPublishedSnapshot.endDate.timeIntervalSince(snapshot.endDate)) <= 2
        else {
            return snapshot
        }

        return self.snapshot(
            identifier: snapshot.identifier,
            title: snapshot.title,
            duration: max(lastPublishedSnapshot.duration, snapshot.duration, snapshot.remainingTime(at: now)),
            endDate: lastPublishedSnapshot.endDate,
            isPaused: false,
            pausedRemaining: nil
        )
    }

    func publish(snapshot: ClockTimerSnapshot?) {
        guard snapshot != lastPublishedSnapshot else { return }
        lastPublishedSnapshot = snapshot

        DispatchQueue.main.async { [weak self] in
            self?.onSnapshotChange?(snapshot)
        }
    }

    func scheduleCompletionClear(after delay: TimeInterval = 3.2) {
        cancelCompletionClear()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.completionClearWorkItem = nil
            self.clearTrackedTimer()
        }

        completionClearWorkItem = workItem
        queue.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    func cancelCompletionClear() {
        completionClearWorkItem?.cancel()
        completionClearWorkItem = nil
    }

    func beginTracking(timerID: String) {
        let normalizedID = timerID
            .trimmingCharacters(in: CharacterSet(charactersIn: " <>"))
            .uppercased()

        guard !normalizedID.isEmpty else { return }
        guard normalizedID != trackedTimerID else { return }

        trackedTimerID = normalizedID
        preferredTitle = nil
        preferredDuration = nil
        totalDurationHint = preferencesTimer?.duration
        if totalDurationHint != nil, currentRemaining == nil {
            currentRemaining = totalDurationHint
        }
        currentPausedState = preferencesTimer?.state == .paused
        cancelCompletionClear()
        syncActiveMonitoringMode()
    }

    func clearTrackedTimer() {
        cancelCompletionClear()
        trackedTimerID = nil
        preferredTitle = nil
        preferredDuration = nil
        totalDurationHint = nil
        currentRemaining = nil
        currentPausedState = false
        publish(snapshot: nil)
        syncActiveMonitoringMode()
    }

    func reloadPreferencesTimer() {
        if isMonitoringActive && fileMonitor == nil {
            attachFileMonitorIfPossible()
        }

        let previousTimer = preferencesTimer
        preferencesTimer = loadPreferencesTimer()

        guard let preferencesTimer else {
            totalDurationHint = nil
            if trackedTimerID == nil {
                publish(snapshot: nil)
            }
            syncActiveMonitoringMode()
            return
        }

        if trackedTimerID == nil, preferencesTimer.state.isActive {
            beginTracking(timerID: preferencesTimer.identifier)
        }

        if preferencesTimer.duration > 0 {
            totalDurationHint = max(totalDurationHint ?? 0, preferencesTimer.duration)
        }

        switch preferencesTimer.state {
        case .running:
            currentPausedState = false
            if currentRemaining == nil {
                let initialRemaining: TimeInterval
                if let lastMod = preferencesTimer.lastModified {
                    let elapsed = dateProvider().timeIntervalSince(lastMod)
                    if elapsed >= 0 && elapsed < preferencesTimer.duration {
                        initialRemaining = max(1, preferencesTimer.duration - elapsed)
                    } else {
                        initialRemaining = preferencesTimer.duration
                    }
                } else {
                    initialRemaining = preferencesTimer.duration
                }
                recordRemaining(initialRemaining, paused: false)
            } else if previousTimer?.duration != preferencesTimer.duration || previousTimer?.state != preferencesTimer.state {
                publishCurrentSnapshot()
            }

        case .paused:
            currentPausedState = true
            if currentRemaining == nil {
                recordRemaining(preferencesTimer.duration, paused: true)
            } else if previousTimer?.state != preferencesTimer.state {
                publishCurrentSnapshot()
            }

        case .fired:
            if currentRemaining == nil {
                recordRemaining(0, paused: false)
            } else if (currentRemaining ?? 0) <= 0 {
                scheduleCompletionClear()
            }

        case .stopped:
            guard completionClearWorkItem == nil else { break }
            if currentRemaining == nil || (currentRemaining ?? 0) <= 0 {
                clearTrackedTimer()
            }

        case .unknown:
            break
        }

        syncActiveMonitoringMode()
    }

    func loadPreferencesTimer() -> PreferencesTimer? {
        CFPreferencesAppSynchronize(metadataDomain)

        guard
            let container = CFPreferencesCopyAppValue("MTTimers" as CFString, metadataDomain) as? [String: Any],
            let rawTimers = container["MTTimers"] as? [[String: Any]]
        else {
            return nil
        }

        let timers = rawTimers.compactMap { entry -> PreferencesTimer? in
            guard let timer = entry["$MTTimer"] as? [String: Any] else { return nil }

            let identifier = timer["MTTimerID"] as? String ?? UUID().uuidString
            let rawTitle = (timer["MTTimerTitle"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = (rawTitle?.isEmpty == false) ? rawTitle! : "Timer"
            let duration = timer["MTTimerDuration"] as? TimeInterval ?? 0
            let rawState = timer["MTTimerState"] as? Int ?? 0

            return PreferencesTimer(
                identifier: identifier,
                title: title,
                duration: duration,
                state: PreferencesTimer.State(rawValue: rawState) ?? .unknown,
                lastModified: timer["MTTimerLastModifiedDate"] as? Date
            )
        }

        if let activeTimer = timers.first(where: { $0.state.isActive }) {
            return activeTimer
        }

        return timers.sorted { lhs, rhs in
            (lhs.lastModified ?? .distantPast) > (rhs.lastModified ?? .distantPast)
        }.first
    }

    func cachedRegex(for pattern: String) -> NSRegularExpression? {
        if let existing = regexCache[pattern] {
            return existing
        }
        guard let compiled = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }
        regexCache[pattern] = compiled
        return compiled
    }

    func firstMatch(pattern: String, in text: String) -> String? {
        guard let regex = cachedRegex(for: pattern) else {
            return nil
        }

        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard
            let match = regex.firstMatch(in: text, range: fullRange),
            match.numberOfRanges >= 2,
            let swiftRange = Range(match.range(at: 1), in: text)
        else {
            return nil
        }

        return String(text[swiftRange])
    }

    func parseLoggedTimers(from message: String) -> [LoggedTimerSummary] {
        guard let regex = cachedRegex(for: "<MT(?:Mutable)?Timer:[^>]+>") else {
            return []
        }

        let fullRange = NSRange(message.startIndex..<message.endIndex, in: message)
        return regex.matches(in: message, range: fullRange).compactMap { match in
            guard let swiftRange = Range(match.range, in: message) else {
                return nil
            }

            let timerDescription = String(message[swiftRange])
            guard let identifier = firstMatch(
                pattern: "TimerID:\\s*([A-Fa-f0-9\\-]+)",
                in: timerDescription
            ) else {
                return nil
            }

            let stateToken = firstMatch(pattern: "state:([A-Za-z]+)", in: timerDescription)?.lowercased()
            let state = Self.preferencesState(from: stateToken)
            let title = firstMatch(pattern: "Title:\\s*([^,]+)", in: timerDescription)
            let duration = firstMatch(
                pattern: "duration:([0-9]+(?:\\.[0-9]+)?)",
                in: timerDescription
            ).flatMap(Double.init)

            return LoggedTimerSummary(
                identifier: identifier.uppercased(),
                state: state,
                title: title,
                duration: duration
            )
        }
    }

    static func preferencesState(from token: String?) -> PreferencesTimer.State? {
        switch token {
        case "running":
            return .running
        case "paused":
            return .paused
        case "stopped":
            return .stopped
        case "fired":
            return .fired
        default:
            return nil
        }
    }

    func startAccessibilityFallbackIfPossible() {
        #if canImport(ApplicationServices)
        guard AXIsProcessTrusted() else {
            logger.debug("Skipping Accessibility fallback because AX permission is missing")
            postAccessibilityWarningIfNeeded()
            return
        }

        guard accessibilityTicker == nil else { return }

        let ticker = DispatchSource.makeTimerSource(queue: queue)
        let intervalMs = max(100, Int(fallbackPollInterval * 1000))
        ticker.schedule(deadline: .now(), repeating: .milliseconds(intervalMs), leeway: .milliseconds(250))
        ticker.setEventHandler { [weak self] in
            self?.pollAccessibilityTimer()
        }
        ticker.resume()
        accessibilityTicker = ticker
        #endif
    }

    func stopAccessibilityFallback() {
        accessibilityTicker?.setEventHandler {}
        accessibilityTicker?.cancel()
        accessibilityTicker = nil

        #if canImport(ApplicationServices)
        menuBarTimerItem = nil
        lastMenuBarScanTime = .distantPast
        #endif
    }

    #if canImport(ApplicationServices)
    func pollAccessibilityTimer() {
        if !hasActiveTimer && !isClockAppRunning() {
            stopAccessibilityFallback()
            return
        }

        if logProcess != nil, trackedTimerID != nil, currentRemaining != nil {
            return
        }

        if menuBarTimerItem == nil {
            let now = dateProvider()
            guard now.timeIntervalSince(lastMenuBarScanTime) >= 5.0 else {
                if logProcess == nil, preferencesTimer?.state.isActive != true {
                    clearTrackedTimer()
                }
                return
            }
            lastMenuBarScanTime = now
            menuBarTimerItem = findMenuBarTimerItem()
        }

        guard let menuBarTimerItem else {
            if logProcess == nil, preferencesTimer?.state.isActive != true {
                clearTrackedTimer()
            }
            return
        }

        guard let sample = extractMenuBarSample(from: menuBarTimerItem) else {
            self.menuBarTimerItem = nil
            if logProcess == nil, preferencesTimer?.state.isActive != true {
                clearTrackedTimer()
            }
            return
        }

        if trackedTimerID == nil, let preferencesTimer, preferencesTimer.state.isActive {
            beginTracking(timerID: preferencesTimer.identifier)
        }

        recordRemaining(sample.remaining, paused: sample.isPaused)
    }

    func findMenuBarTimerItem() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        guard let menuBar: AXUIElement = axAttribute(kAXMenuBarAttribute, from: systemWide) else {
            return nil
        }

        let children: [AXUIElement] = axAttribute(kAXChildrenAttribute, from: menuBar) ?? []
        return children.first(where: looksLikeTimerMenuBarItem)
    }

    func looksLikeTimerMenuBarItem(_ element: AXUIElement) -> Bool {
        let candidates = [
            accessibilityString(for: kAXIdentifierAttribute, in: element),
            accessibilityString(for: kAXTitleAttribute, in: element),
            accessibilityString(for: kAXValueAttribute, in: element)
        ].compactMap { $0 }

        if candidates.contains(where: { $0.localizedCaseInsensitiveContains("timer") }) {
            return true
        }

        if candidates.contains(where: { parseCountdownToken(from: $0) != nil }) {
            return true
        }

        let children: [AXUIElement] = axAttribute(kAXChildrenAttribute, from: element) ?? []
        for child in children {
            let childCandidates = [
                accessibilityString(for: kAXTitleAttribute, in: child),
                accessibilityString(for: kAXValueAttribute, in: child)
            ].compactMap { $0 }

            if childCandidates.contains(where: { parseCountdownToken(from: $0) != nil }) {
                return true
            }
        }

        return false
    }

    func extractMenuBarSample(from element: AXUIElement) -> MenuBarTimerSample? {
        let candidates = [
            accessibilityString(for: kAXValueAttribute, in: element),
            accessibilityString(for: kAXTitleAttribute, in: element)
        ].compactMap { $0 }

        for candidate in candidates {
            if let sample = menuBarSample(from: candidate) {
                return sample
            }
        }

        let children: [AXUIElement] = axAttribute(kAXChildrenAttribute, from: element) ?? []
        for child in children {
            let childCandidates = [
                accessibilityString(for: kAXValueAttribute, in: child),
                accessibilityString(for: kAXTitleAttribute, in: child)
            ].compactMap { $0 }

            for candidate in childCandidates {
                if let sample = menuBarSample(from: candidate) {
                    return sample
                }
            }
        }

        return nil
    }

    func menuBarSample(from rawValue: String) -> MenuBarTimerSample? {
        guard let remaining = parseCountdownToken(from: rawValue) else {
            return nil
        }

        let normalized = rawValue.lowercased()
        let isPaused = normalized.contains("pause") ||
            normalized.contains("stopped") ||
            normalized.contains("paused")

        return MenuBarTimerSample(remaining: remaining, isPaused: isPaused)
    }

    func parseCountdownToken(from text: String) -> TimeInterval? {
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        if let numericRegex = Self.numericCountdownRegex,
           let match = numericRegex.firstMatch(in: text, range: fullRange),
           let range = Range(match.range, in: text) {
            let components = text[range].split(separator: ":").compactMap { Double($0) }
            switch components.count {
            case 1:
                return components[0]
            case 2:
                return (components[0] * 60) + components[1]
            case 3:
                return (components[0] * 3600) + (components[1] * 60) + components[2]
            default:
                break
            }
        }

        guard let regex = Self.unitCountdownRegex else {
            return nil
        }

        let matches = regex.matches(in: text, range: fullRange)
        guard !matches.isEmpty else { return nil }

        var total: TimeInterval = 0
        for match in matches {
            guard match.numberOfRanges == 3,
                  let valueRange = Range(match.range(at: 1), in: text),
                  let unitRange = Range(match.range(at: 2), in: text),
                  let value = Double(text[valueRange]) else {
                continue
            }

            switch text[unitRange] {
            case "h":
                total += value * 3600
            case "m":
                total += value * 60
            case "s":
                total += value
            default:
                break
            }
        }

        return total > 0 ? total : nil
    }

    func axAttribute<T>(_ attribute: String, from element: AXUIElement) -> T? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard result == .success else {
            return nil
        }
        return value as? T
    }

    func accessibilityString(for attribute: String, in element: AXUIElement) -> String? {
        guard let value: String = axAttribute(attribute, from: element) else {
            return nil
        }

        let trimmed = value.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
    #endif

    func postAccessibilityWarningIfNeeded() {
        guard !didWarnAboutAccessibility else { return }
        didWarnAboutAccessibility = true
        logger.error("Accessibility permission is required to mirror Clock timers")

        DispatchQueue.main.async {
            debugPrint(
                "[ClockTimerMonitor] Accessibility permission is recommended to mirror Clock timers. " +
                "Grant access in System Settings -> Privacy & Security -> Accessibility."
            )
        }
    }
}
