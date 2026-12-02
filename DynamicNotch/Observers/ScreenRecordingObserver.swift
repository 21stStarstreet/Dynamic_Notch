// ScreenRecordingObserver.swift
// DynamicNotch / Observers
//
// Detects when macOS native screen recording (Cmd+Shift+5 / QuickTime)
// is ACTIVELY recording video.
//
// Key Detection Strategy
// ──────────────────────
// 1. Toolbar & Countdown Suppression:
//    When the user invokes Cmd+Shift+5 or when a 5s/10s countdown is active,
//    `com.apple.screencaptureui` is active and NO video file has been opened yet.
//    We suppress the indicator until capture officially commences.
// 2. Open Video File Handle Inspection:
//    The moment countdown hits 0 and video frames start being captured,
//    the recording process (`screencaptureui` / `screencapture`) opens a write handle
//    to the target `.mov` / `.mp4` file.
//    We inspect open file handles in-process via `proc_pidinfo` / `proc_pidfdinfo`.
//    If and only if an active `.mov` / `.mp4` file handle is open, recording is in progress.
// 3. Accurate Start Date:
//    The creation date of the newly created movie file gives the exact
//    timestamp when frames began recording, starting the counter at 00:00.
// 4. Instant Workspace Lifecycle Hook:
//    Listens to `screencaptureui` deactivation and termination notifications
//    to trigger state checks with zero delay the millisecond countdown finishes or recording stops.

import Foundation
import CoreGraphics
import AppKit
import Darwin

@_silgen_name("CGSIsScreenWatcherPresent")
private func CGSIsScreenWatcherPresent() -> Bool

final class ScreenRecordingObserver: ObservableObject, ObserverLifecycleManaging {

    @Published private(set) var isRecording: Bool = false
    @Published private(set) var recordingStartDate: Date? = nil

    private var isSimulating: Bool = false
    private let checkQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.screenrecording", qos: .utility)
    private var isCheckInFlight: Bool = false
    private var pollTimer: DispatchSourceTimer?
    private var currentPollInterval: TimeInterval = 0
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false

    init(autoStart: Bool = true) {
        isLifecycleStarted = autoStart
        if autoStart {
            startMonitoring()
        }
    }

    deinit {
        tearDownMonitoring()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            startMonitoring()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        tearDownMonitoring()
        if isRecording {
            isRecording = false
        }
        recordingStartDate = nil
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            stopPollTimer()
        } else if isLifecycleStarted {
            if workspaceObservers.isEmpty {
                startMonitoring()
            } else {
                schedulePollTimer(interval: isRecording ? 1.0 : 2.0)
                checkRecordingState()
            }
        }
    }

    private func tearDownMonitoring() {
        pollTimer?.cancel()
        pollTimer = nil
        currentPollInterval = 0
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    private func startMonitoring() {
        schedulePollTimer(interval: 2.0)

        // Instant reaction via NSWorkspace notifications
        if workspaceObservers.isEmpty {
            let center = NSWorkspace.shared.notificationCenter

            let launchObs = center.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.bundleIdentifier == "com.apple.screencaptureui" else { return }
                self?.checkRecordingState()
            }
            workspaceObservers.append(launchObs)

            // When screencaptureui deactivates (countdown reaches 0 and recording begins!)
            let deactObs = center.addObserver(
                forName: NSWorkspace.didDeactivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.bundleIdentifier == "com.apple.screencaptureui" else { return }
                self?.checkRecordingState()
            }
            workspaceObservers.append(deactObs)

            // When screencaptureui terminates (recording is stopped and saved!)
            let termObs = center.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.bundleIdentifier == "com.apple.screencaptureui" else { return }
                self?.checkRecordingState()
            }
            workspaceObservers.append(termObs)

            let sleepObs = center.addObserver(
                forName: NSWorkspace.screensDidSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.stopPollTimer()
            }
            workspaceObservers.append(sleepObs)

            let wakeObs = center.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.schedulePollTimer(interval: self.isRecording ? 1.0 : 2.0)
                self.checkRecordingState()
            }
            workspaceObservers.append(wakeObs)
        }

        checkRecordingState()
    }

    private func schedulePollTimer(interval: TimeInterval) {
        guard pollTimer == nil || abs(currentPollInterval - interval) > 0.1 else { return }
        stopPollTimer()
        currentPollInterval = interval

        let timer = DispatchSource.makeTimerSource(queue: .main)
        let intervalMs = Int(interval * 1000)
        let leewayMs = interval > 1.5 ? 400 : 200
        timer.schedule(deadline: .now() + .milliseconds(intervalMs), repeating: .milliseconds(intervalMs), leeway: .milliseconds(leewayMs))
        timer.setEventHandler { [weak self] in
            self?.checkRecordingState()
        }
        timer.resume()
        pollTimer = timer
    }

    private func stopPollTimer() {
        pollTimer?.cancel()
        pollTimer = nil
        currentPollInterval = 0
    }

    private func checkRecordingState() {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        guard !isSimulating, !isCheckInFlight else { return }
        isCheckInFlight = true

        checkQueue.async { [weak self] in
            let (active, startDate) = Self.detectActiveScreenRecording()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCheckInFlight = false
                guard !self.isSimulating, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                if self.isRecording != active {
                    if active {
                        self.recordingStartDate = startDate ?? Date()
                        self.isRecording = true
                    } else {
                        self.recordingStartDate = nil
                        self.isRecording = false
                    }
                    self.schedulePollTimer(interval: active ? 1.0 : 2.0)
                }
            }
        }
    }

    private static func detectActiveScreenRecording() -> (isRecording: Bool, startDate: Date?) {
        // Fast Gate: If CoreGraphics reports no screen watcher is active AND no screencaptureui app is running,
        // screen recording CANNOT be active. Skip expensive process listing and lsof forks!
        let screencaptureApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").first
        let hasWatcher = CGSIsScreenWatcherPresent()

        if screencaptureApp == nil && !hasWatcher {
            return (false, nil)
        }

        // 1. Toolbar & Countdown Suppression:
        // When the screenshot overlay (toolbar or countdown window) is active and frontmost,
        // recording has NOT started yet. Skip process scan completely!
        if let app = screencaptureApp, app.isActive {
            return (false, nil)
        }

        let candidates = findCandidateRecordingPIDs()

        // If no candidate capture processes exist at all, recording cannot be active
        guard !candidates.isEmpty else {
            return (false, nil)
        }

        // 2. Check each candidate process for an actively open `.mov` / `.mp4` video file handle.
        for candidate in candidates {
            let (isOpen, _, fileStartDate) = checkOpenVideoFile(pid: candidate.pid)
            if isOpen {
                return (true, fileStartDate ?? Date())
            }
        }

        // 3. Fallback: CoreGraphics Screen Watcher check
        if hasWatcher {
            return (true, Date())
        }

        return (false, nil)
    }

    /// Finds candidate process IDs responsible for screen recording on macOS:
    /// - `com.apple.screencaptureui` (native Cmd+Shift+5 UI and recording daemon)
    /// - `screencapture` / `screencaptureui` (CLI and background processes via sysctl)
    /// - `com.apple.QuickTimePlayerX` (QuickTime Player screen recording)
    private static func findCandidateRecordingPIDs() -> [(name: String, pid: pid_t)] {
        var candidates: [(String, pid_t)] = []

        // 1. Check targeted running applications with bundle identifiers
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui") {
            candidates.append(("screencaptureui", app.processIdentifier))
        }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.QuickTimePlayerX") {
            let pid = app.processIdentifier
            if !candidates.contains(where: { $0.1 == pid }) {
                candidates.append(("QuickTimePlayerX", pid))
            }
        }

        // 2. Check kernel sysctl for CLI tools or daemons
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size: Int = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else {
            return candidates
        }

        let stride = MemoryLayout<kinfo_proc>.stride
        let count = size / stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)
        guard sysctl(&mib, 4, &procs, &size, nil, 0) == 0 else {
            return candidates
        }

        let actualCount = size / stride
        for i in 0..<actualCount {
            let name = withUnsafePointer(to: &procs[i].kp_proc.p_comm) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: 17) { cStr in
                    String(cString: cStr)
                }
            }
            let lower = name.lowercased()
            if lower == "screencapture" || lower == "screencaptureui" {
                let pid = procs[i].kp_proc.p_pid
                if !candidates.contains(where: { $0.1 == pid }) {
                    candidates.append((name, pid))
                }
            }
        }

        return candidates
    }

    /// Inspects open file descriptors of a process in-process via Darwin `proc_pidinfo`
    private static func checkOpenVideoFile(pid: pid_t) -> (isOpen: Bool, path: String?, startDate: Date?) {
        let rawSize = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard rawSize > 0 else { return (false, nil, nil) }

        let fdStride = MemoryLayout<proc_fdinfo>.stride
        let capacity = (Int(rawSize) / fdStride) + 16
        var fdInfos = [proc_fdinfo](repeating: proc_fdinfo(), count: capacity)
        let allocSize = Int32(capacity * fdStride)

        let actualSize = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fdInfos, allocSize)
        guard actualSize > 0 else { return (false, nil, nil) }

        let actualCount = Int(actualSize) / fdStride
        let vnodeSize = Int32(MemoryLayout<vnode_fdinfowithpath>.stride)

        for i in 0..<actualCount {
            guard fdInfos[i].proc_fdtype == PROX_FDTYPE_VNODE else { continue }
            var vnodeInfo = vnode_fdinfowithpath()
            let ret = proc_pidfdinfo(pid, fdInfos[i].proc_fd, PROC_PIDFDVNODEPATHINFO, &vnodeInfo, vnodeSize)
            guard ret == vnodeSize else { continue }

            let path = withUnsafePointer(to: &vnodeInfo.pvip.vip_path) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) {
                    String(cString: $0)
                }
            }
            let lower = path.lowercased()
            if lower.contains(".mov") || lower.contains(".mp4") || lower.contains(".m4v") {
                if let attr = try? FileManager.default.attributesOfItem(atPath: path) {
                    let creation = (attr[.creationDate] as? Date) ?? (attr[.modificationDate] as? Date) ?? Date()
                    return (true, path, creation)
                }
                return (true, path, Date())
            }
        }

        return (false, nil, nil)
    }

    /// Gracefully stop the native screen recording if running
    func stopRecording() {
        if isSimulating {
            DispatchQueue.main.async {
                self.isSimulating = false
                self.recordingStartDate = nil
                self.isRecording = false
            }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let pkillURL = URL(fileURLWithPath: "/usr/bin/pkill")

            // Terminate screencapture CLI process if active
            let task1 = Process()
            task1.executableURL = pkillURL
            task1.arguments = ["-INT", "-x", "screencapture"]
            task1.standardOutput = FileHandle.nullDevice
            task1.standardError = FileHandle.nullDevice
            try? task1.run()

            // Terminate screencaptureui recording daemon (saves and finalizes the recording)
            let task2 = Process()
            task2.executableURL = pkillURL
            task2.arguments = ["-INT", "-x", "screencaptureui"]
            task2.standardOutput = FileHandle.nullDevice
            task2.standardError = FileHandle.nullDevice
            try? task2.run()
        }
    }

    /// Toggle simulated screen recording for debug and UI testing
    func simulateScreenRecordingToggle() {
        if isRecording {
            isSimulating = false
            recordingStartDate = nil
            isRecording = false
        } else {
            isSimulating = true
            recordingStartDate = Date()
            isRecording = true
        }
    }
}
