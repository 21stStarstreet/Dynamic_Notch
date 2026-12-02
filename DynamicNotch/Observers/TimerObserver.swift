// TimerObserver.swift
// DynamicNotch / Observers
//
// Apple-grade Timer Coordinator & Facade for Dynamic Notch.
// Orchestrates:
// 1. System Clock Mirroring: ClockTimerMonitor (Unified Logging + Plist + AX fallback)
// 2. System Clock Control: ClockTimerController (AXUIElement programatic clicker)
// 3. In-App Countdown Engine: LocalTimerViewModel (drift-free 100ms ticker)
// 4. Alarm Sound Manager: TimerSoundPlayer (looping AVAudioPlayer / NSSound)
//
// Maintains 100% backward and forward compatibility with NotchViewModel and Live Activity views.

import Foundation
import Combine
import AppKit

@MainActor
final class TimerObserver: ObservableObject, ObserverLifecycleManaging {

    enum ActiveSource: Equatable {
        case none
        case system
        case local
    }

    // MARK: - Published State

    @Published private(set) var activeTimer: TimerItem? = nil

    // MARK: - Subsystems

    private var clockMonitor: ClockTimerMonitoring
    private var clockController: ClockTimerControlling
    private let localTimerVM: LocalTimerViewModel
    private let soundPlayer: TimerSoundPlaying

    // MARK: - State Tracking

    private(set) var activeSource: ActiveSource = .none
    private var isManuallyCancelled: Bool = false
    private var cancelledTimerIDString: String? = nil
    private var cancelledTimerDuration: TimeInterval? = nil
    private var dismissedTimerIDs: Set<String> = []
    private var dismissedTimerOrder: [String] = []
    private let maxDismissedTimerIDs = 50

    private var uiExpirationWorkItem: DispatchWorkItem?
    private var completionWorkItem: DispatchWorkItem?
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    // MARK: - Initialization / Deinitialization

    convenience init(autoStart: Bool = true) {
        self.init(
            clockMonitor: ClockTimerMonitor(),
            clockController: ClockTimerController(),
            localTimerVM: LocalTimerViewModel(),
            soundPlayer: TimerSoundPlayer.shared,
            autoStart: autoStart
        )
    }

    init(
        clockMonitor: ClockTimerMonitoring,
        clockController: ClockTimerControlling,
        localTimerVM: LocalTimerViewModel,
        soundPlayer: TimerSoundPlaying,
        autoStart: Bool = true
    ) {
        self.clockMonitor = clockMonitor
        self.clockController = clockController
        self.localTimerVM = localTimerVM
        self.soundPlayer = soundPlayer
        self.isLifecycleStarted = autoStart

        setupSubsystems(autoStart: autoStart)
    }

    deinit {
        uiExpirationWorkItem?.cancel()
        completionWorkItem?.cancel()
        clockMonitor.stopMonitoring()
        localTimerVM.stop()
    }

    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            clockMonitor.startMonitoring()
        }
    }

    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        uiExpirationWorkItem?.cancel()
        uiExpirationWorkItem = nil
        completionWorkItem?.cancel()
        completionWorkItem = nil
        clockMonitor.stopMonitoring()
        localTimerVM.stop()
        soundPlayer.stop()
        activeTimer = nil
        activeSource = .none
    }

    func shutdown() {
        isLifecycleStarted = false
        uiExpirationWorkItem?.cancel()
        uiExpirationWorkItem = nil
        completionWorkItem?.cancel()
        completionWorkItem = nil
        clockMonitor.stopMonitoringSynchronously()
        localTimerVM.stop()
        soundPlayer.stop()
        activeTimer = nil
        activeSource = .none
    }

    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            if activeTimer == nil {
                clockMonitor.stopMonitoring()
            }
        } else if isLifecycleStarted {
            clockMonitor.startMonitoring()
        }
    }

    // MARK: - Subsystems Setup

    private func setupSubsystems(autoStart: Bool) {
        // 1. Clock.app / MobileTimer system monitor callback
        clockMonitor.onSnapshotChange = { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.handleClockSnapshot(snapshot)
            }
        }
        if autoStart {
            clockMonitor.startMonitoring()
        }

        // 2. Local Timer ViewModel callbacks
        localTimerVM.onTick = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleLocalTimerTick()
            }
        }

        localTimerVM.onTimerFinished = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleLocalTimerFinished()
            }
        }
    }

    // MARK: - System Snapshot Handler

    private func handleClockSnapshot(_ snapshot: ClockTimerSnapshot?) {
        // If a local timer is currently running, do not let background snapshots clobber it
        if activeSource == .local {
            return
        }

        guard let snapshot = snapshot else {
            if activeSource == .system {
                handleNoActiveSystemTimer()
            }
            return
        }

        // Check if user has explicitly cancelled this specific timer from DynamicNotch:
        if isManuallyCancelled {
            let matchesID = (cancelledTimerIDString != nil && snapshot.identifier == cancelledTimerIDString)
                || dismissedTimerIDs.contains(snapshot.identifier)

            if matchesID {
                // The native timer was cancelled by the user from DynamicNotch. Suppress resurrection.
                return
            } else {
                // A new, distinct timer was started in macOS Clock app!
                isManuallyCancelled = false
                cancelledTimerIDString = nil
                cancelledTimerDuration = nil
            }
        }

        let isNewSession = activeSource != .system || activeTimer == nil
        activeSource = .system
        let stableID = (!isNewSession && activeTimer != nil)
            ? activeTimer!.id
            : (UUID(uuidString: snapshot.identifier) ?? UUID())

        var resolvedTitle = snapshot.title
        if resolvedTitle.isEmpty || resolvedTitle == "CURRENT_TIMER" || resolvedTitle == "Timer" {
            resolvedTitle = isTurkish ? "Zamanlayıcı" : "Timer"
        }

        if let existing = activeTimer, !isNewSession {
            // Existing tracked system timer
            var updated = existing
            updated.title = resolvedTitle
            updated.totalDuration = snapshot.duration
            updated.isPaused = snapshot.isPaused

            if snapshot.isPaused {
                updated.remainingWhenPaused = snapshot.pausedRemaining ?? snapshot.remainingTime()
                stopUITicker()
            } else {
                updated.remainingWhenPaused = nil
                updated.endDate = snapshot.endDate
            }

            let pausedRemainingChanged: Bool = {
                switch (existing.remainingWhenPaused, updated.remainingWhenPaused) {
                case (nil, nil):
                    return false
                case (let a?, let b?):
                    return abs(a - b) > 0.05
                default:
                    return true
                }
            }()

            let meaningfullyChanged =
                existing.title != updated.title ||
                abs(existing.totalDuration - updated.totalDuration) > 0.05 ||
                existing.isPaused != updated.isPaused ||
                pausedRemainingChanged ||
                (!updated.isPaused && abs(existing.endDate.timeIntervalSince(updated.endDate)) > 0.6)

            if meaningfullyChanged {
                self.activeTimer = updated
            }

            if !updated.isPaused && (uiExpirationWorkItem == nil || meaningfullyChanged) {
                startUITicker()
            }

            if updated.isExpired {
                handleSystemTimerExpiration()
            }
        } else {
            // New system timer detected
            let item = TimerItem(
                id: stableID,
                title: resolvedTitle,
                totalDuration: snapshot.duration,
                endDate: snapshot.endDate,
                isPaused: snapshot.isPaused,
                remainingWhenPaused: snapshot.pausedRemaining
            )

            self.activeTimer = item

            if snapshot.isPaused {
                stopUITicker()
            } else {
                startUITicker()
            }

            if item.isExpired {
                handleSystemTimerExpiration()
            }
        }
    }

    private func handleNoActiveSystemTimer() {
        guard activeSource == .system else { return }
        stopUITicker()
        completionWorkItem?.cancel()
        completionWorkItem = nil
        activeSource = .none
        activeTimer = nil
    }

    // MARK: - Local Timer Handlers

    private func handleLocalTimerTick() {
        guard activeSource == .local, let current = activeTimer else { return }
        var updated = current
        updated.isPaused = localTimerVM.state == .paused
        if updated.isPaused {
            updated.remainingWhenPaused = localTimerVM.remainingTime
        } else {
            updated.remainingWhenPaused = nil
            if let end = localTimerVM.endDate {
                updated.endDate = end
            }
        }

        let pausedRemainingChanged: Bool = {
            switch (current.remainingWhenPaused, updated.remainingWhenPaused) {
            case (nil, nil):
                return false
            case (let a?, let b?):
                return abs(a - b) > 0.05
            default:
                return true
            }
        }()

        let meaningfullyChanged =
            current.isPaused != updated.isPaused ||
            pausedRemainingChanged ||
            (!updated.isPaused && abs(current.endDate.timeIntervalSince(updated.endDate)) > 0.05)

        if meaningfullyChanged {
            self.activeTimer = updated
        }
    }

    private func handleLocalTimerFinished() {
        guard activeSource == .local else { return }
        stopUITicker()

        // Update activeTimer to expired 00:00
        if var current = activeTimer {
            current.endDate = Date()
            current.isPaused = false
            current.remainingWhenPaused = 0
            self.activeTimer = current
        }

        // Play alarm acoustic loop
        soundPlayer.play(sound: .radar, isSoundEnabled: true, loop: true)

        // Keep expired card visible for 5 seconds before dismiss
        completionWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.soundPlayer.stop()
                self?.activeTimer = nil
                self?.activeSource = .none
            }
        }
        completionWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }

    private func handleSystemTimerExpiration() {
        stopUITicker()

        if let sound = NSSound(named: "Glass") {
            sound.play()
        } else {
            NSSound.beep()
        }

        completionWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self = self, self.activeSource == .system else { return }
                self.activeTimer = nil
                self.activeSource = .none
            }
        }
        completionWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }

    // MARK: - Public Controls

    /// Starts a new local countdown timer with the specified duration in seconds.
    func startTimer(duration: TimeInterval, title: String = "Timer") {
        guard duration > 0 else { return }

        // Stop any running alarm sound
        soundPlayer.stop()
        completionWorkItem?.cancel()
        completionWorkItem = nil

        // Clear suppression state
        isManuallyCancelled = false
        cancelledTimerIDString = nil
        cancelledTimerDuration = nil
        dismissedTimerIDs.removeAll()
        dismissedTimerOrder.removeAll()

        activeSource = .local

        let item = TimerItem(
            id: UUID(),
            title: title,
            totalDuration: duration,
            endDate: Date().addingTimeInterval(duration),
            isPaused: false,
            remainingWhenPaused: nil
        )

        self.activeTimer = item
        localTimerVM.start(duration: duration)
        startUITicker()
    }

    /// Toggles play / pause for the currently active timer (system or local).
    func togglePlayPause() {
        guard let current = activeTimer else { return }
        if current.isPaused {
            resume()
        } else {
            pause()
        }
    }

    /// Pauses the active timer.
    func pause() {
        guard var current = activeTimer, !current.isPaused else { return }

        // Optimistic UI update for immediate response
        current.isPaused = true
        current.remainingWhenPaused = current.remaining
        activeTimer = current
        stopUITicker()

        switch activeSource {
        case .system:
            Task { [weak self] in
                guard let self = self else { return }
                _ = await self.clockController.togglePauseResume()
            }
        case .local:
            localTimerVM.pause()
        case .none:
            break
        }
    }

    /// Resumes the active timer.
    func resume() {
        guard var current = activeTimer, current.isPaused else { return }

        // Optimistic UI update for immediate response
        let rem = current.remainingWhenPaused ?? current.remaining
        current.isPaused = false
        current.remainingWhenPaused = nil
        current.endDate = Date().addingTimeInterval(rem)
        activeTimer = current
        startUITicker()

        switch activeSource {
        case .system:
            Task { [weak self] in
                guard let self = self else { return }
                _ = await self.clockController.togglePauseResume()
            }
        case .local:
            localTimerVM.resume()
        case .none:
            break
        }
    }

    /// Cancels and clears the active timer immediately.
    func cancel() {
        soundPlayer.stop()
        completionWorkItem?.cancel()
        completionWorkItem = nil
        stopUITicker()

        switch activeSource {
        case .system:
            isManuallyCancelled = true
            if let id = activeTimer?.id.uuidString {
                cancelledTimerIDString = id
                recordDismissedTimerID(id)
            }
            if let dur = activeTimer?.totalDuration {
                cancelledTimerDuration = dur
            }

            Task { [weak self] in
                guard let self = self else { return }
                _ = await self.clockController.stopTimer()
            }

        case .local:
            localTimerVM.stop()

        case .none:
            break
        }

        activeTimer = nil
        activeSource = .none
    }

    private func recordDismissedTimerID(_ id: String) {
        guard dismissedTimerIDs.insert(id).inserted else { return }
        dismissedTimerOrder.append(id)
        while dismissedTimerOrder.count > maxDismissedTimerIDs {
            let evicted = dismissedTimerOrder.removeFirst()
            dismissedTimerIDs.remove(evicted)
        }
    }

    /// Adds incremental seconds (e.g. +60s) to the active countdown.
    func addTime(seconds: TimeInterval) {
        guard var current = activeTimer, seconds > 0 else { return }

        if current.isPaused {
            let existing = current.remainingWhenPaused ?? current.remaining
            current.remainingWhenPaused = existing + seconds
            current.totalDuration += seconds
        } else {
            current.endDate = current.endDate.addingTimeInterval(seconds)
            current.totalDuration += seconds
        }
        activeTimer = current

        if activeSource == .local {
            localTimerVM.totalTime += seconds
            if localTimerVM.state == .paused {
                localTimerVM.pausedRemaining = (localTimerVM.pausedRemaining ?? 0) + seconds
            } else if let end = localTimerVM.endDate {
                localTimerVM.endDate = end.addingTimeInterval(seconds)
                localTimerVM.rescheduleExpirationIfRunning()
            }
        }

        if !current.isPaused {
            startUITicker()
        }
    }

    // MARK: - One-Shot Expiration Wakeup (TimelineView handles per-second UI rendering)

    private func startUITicker() {
        stopUITicker()
        guard let current = activeTimer, !current.isPaused else { return }

        let remaining = current.endDate.timeIntervalSinceNow
        if remaining <= 0.05 {
            handleUITick()
            return
        }

        let work = DispatchWorkItem { [weak self] in
            self?.handleUITick()
        }
        uiExpirationWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, remaining), execute: work)
    }

    private func stopUITicker() {
        uiExpirationWorkItem?.cancel()
        uiExpirationWorkItem = nil
    }

    private func handleUITick() {
        guard let current = activeTimer else {
            stopUITicker()
            return
        }

        if current.isExpired {
            if activeSource == .system {
                handleSystemTimerExpiration()
            } else if activeSource == .local {
                handleLocalTimerFinished()
            }
            return
        }

        if !current.isPaused {
            startUITicker()
        }
    }
}
