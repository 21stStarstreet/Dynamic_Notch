// BrightnessObserver.swift
// DynamicNotch / Observers
//
// Observes display brightness via Apple's DisplayServices framework.
// Features Smart Intent Filtering to distinguish deliberate user actions (F1/F2 keys, Control Center)
// from ambient light sensor micro-drifts (Adaptive Brightness / True Tone).
// Hardware IPC queries execute entirely on a dedicated background worker queue, completely
// freeing the Main RunLoop (ProMotion 120 FPS) from blocking WindowServer calls.

import AppKit
import Combine
import CoreGraphics

final class BrightnessObserver: ObservableObject, ObserverLifecycleManaging {

    // MARK: - Published Properties

    /// Current display brightness (0.0 … 1.0).
    @Published private(set) var brightness: Float = 1.0

    /// Emits only on genuine user brightness changes (never on app launch or ambient light sensor drift).
    @Published private(set) var brightnessChangeEvent: Float? = nil

    // MARK: - Private Properties

    private typealias DisplayServicesGetBrightnessType = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias DisplayServicesSetBrightnessType = @convention(c) (UInt32, Float) -> Int32

    private var getBrightnessFunc: DisplayServicesGetBrightnessType?
    private var setBrightnessFunc: DisplayServicesSetBrightnessType?

    private let workerQueue = DispatchQueue(label: "com.dynamicnotch.brightness.worker", qos: .utility)
    private var pollTimer: DispatchSourceTimer?
    private var currentPollIntervalMs: Int = 0
    private var isControlCenterActive: Bool = false
    private var burstDeadline: Date = .distantPast
    private var systemKeyMonitorGlobal: Any?
    private var systemKeyMonitorLocal: Any?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lastReportedBrightness: Float = -1.0
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false
    private var isWorkerPollingAllowed: Bool = true

    /// Threshold for detecting genuine display brightness adjustments (0.009 ≈ 0.9%).
    private let stepThreshold: Float = 0.009

    // MARK: - Init / Deinit

    init(autoStart: Bool = true) {
        isLifecycleStarted = autoStart
        guard autoStart else { return }
        loadDisplayServices()
        if getBrightnessFunc != nil {
            seedInitialBrightness()
            startPolling()
        }
        attachMonitorsAndObservers()
    }

    deinit {
        pollTimer?.cancel()
        pollTimer = nil
        detachMonitorsAndObservers()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if getBrightnessFunc == nil {
            loadDisplayServices()
        }
        attachMonitorsAndObservers()
        if !isLifecyclePaused && getBrightnessFunc != nil {
            seedInitialBrightness()
            startPolling()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        detachMonitorsAndObservers()
        stopPolling()
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            stopPolling()
        } else if isLifecycleStarted && getBrightnessFunc != nil {
            seedInitialBrightness()
            startPolling()
        }
    }

    private func attachMonitorsAndObservers() {
        if workspaceObservers.isEmpty {
            setupDisplaySleepObservers()
        }
        if systemKeyMonitorGlobal == nil && systemKeyMonitorLocal == nil {
            setupSystemBrightnessKeyMonitor()
        }
    }

    private func detachMonitorsAndObservers() {
        if let monitor = systemKeyMonitorGlobal {
            NSEvent.removeMonitor(monitor)
            systemKeyMonitorGlobal = nil
        }
        if let monitor = systemKeyMonitorLocal {
            NSEvent.removeMonitor(monitor)
            systemKeyMonitorLocal = nil
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    // MARK: - Framework Binding

    private func loadDisplayServices() {
        guard getBrightnessFunc == nil else { return }
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY) else {
            return
        }
        if let sym = dlsym(handle, "DisplayServicesGetBrightness") {
            getBrightnessFunc = unsafeBitCast(sym, to: DisplayServicesGetBrightnessType.self)
        }
        if let sym = dlsym(handle, "DisplayServicesSetBrightness") {
            setBrightnessFunc = unsafeBitCast(sym, to: DisplayServicesSetBrightnessType.self)
        }
    }

    // MARK: - Manual Control

    func setBrightness(_ newBrightness: Float) {
        if getBrightnessFunc == nil {
            loadDisplayServices()
        }
        let clamped = max(0.0, min(1.0, newBrightness))
        workerQueue.async { [weak self] in
            guard let self, let setBrightness = self.setBrightnessFunc else { return }
            self.lastReportedBrightness = clamped
            self.burstDeadline = Date().addingTimeInterval(2.0)
            let displayID = CGMainDisplayID()
            let status = setBrightness(displayID, clamped)
            if status == 0 {
                DispatchQueue.main.async {
                    if abs(self.brightness - clamped) >= 0.001 {
                        self.brightness = clamped
                    }
                    self.brightnessChangeEvent = clamped
                }
            }
        }
    }

    // MARK: - Polling & Intent Filtering

    private func setupDisplaySleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let sleepObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.stopPolling()
        }
        let wakeObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused, self.getBrightnessFunc != nil else { return }
            self.seedInitialBrightness()
            self.startPolling()
        }
        let activateObs = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let isCC = app?.bundleIdentifier == "com.apple.controlcenter"
            self?.setControlCenterActive(isCC)
        }
        let deactivateObs = wsCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == "com.apple.controlcenter" {
                self?.setControlCenterActive(false)
            }
        }
        workspaceObservers.append(contentsOf: [sleepObs, wakeObs, activateObs, deactivateObs])
    }

    private func setupSystemBrightnessKeyMonitor() {
        let handleEvent: (NSEvent) -> Void = { [weak self] event in
            guard event.subtype.rawValue == 8 else { return } // NX_SUBTYPE_AUX_CONTROL_BUTTONS
            let data1 = event.data1
            let keyCode = Int32((data1 & 0xFFFF0000) >> 16)
            let keyFlags = (data1 & 0x0000FFFF)
            let keyState = (keyFlags & 0xFF00) >> 8
            guard keyState == 0x0A else { return } // Key down

            // 2 = NX_KEYTYPE_BRIGHTNESS_UP, 3 = NX_KEYTYPE_BRIGHTNESS_DOWN
            if keyCode == 2 || keyCode == 3 {
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.triggerBurstPolling(duration: 2.5)
            }
        }

        systemKeyMonitorGlobal = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { event in
            handleEvent(event)
        }
        systemKeyMonitorLocal = NSEvent.addLocalMonitorForEvents(matching: .systemDefined) { event in
            handleEvent(event)
            return event
        }
    }

    private func setControlCenterActive(_ active: Bool) {
        guard getBrightnessFunc != nil, isLifecycleStarted && !isLifecyclePaused else { return }
        workerQueue.async { [weak self] in
            guard let self, self.isWorkerPollingAllowed, self.isControlCenterActive != active else { return }
            self.isControlCenterActive = active
            self.reschedulePollTimerOnWorker()
        }
    }

    private func triggerBurstPolling(duration: TimeInterval) {
        guard getBrightnessFunc != nil, isLifecycleStarted && !isLifecyclePaused else { return }
        workerQueue.async { [weak self] in
            guard let self, self.isWorkerPollingAllowed else { return }
            self.burstDeadline = max(self.burstDeadline, Date().addingTimeInterval(duration))
            self.reschedulePollTimerOnWorker()
        }
        workerQueue.asyncAfter(deadline: .now() + 0.025) { [weak self] in
            guard let self, self.isWorkerPollingAllowed else { return }
            self.evaluateBrightnessOnWorker()
        }
    }

    private func readCurrentBrightness() -> Float? {
        guard let getBrightness = getBrightnessFunc else { return nil }
        let displayID = CGMainDisplayID()
        var val: Float = 0.0
        let status = getBrightness(displayID, &val)
        guard status == 0 else { return nil }
        return max(0.0, min(1.0, val))
    }

    private func seedInitialBrightness() {
        workerQueue.async { [weak self] in
            guard let self else { return }
            if let current = self.readCurrentBrightness() {
                self.lastReportedBrightness = current
                DispatchQueue.main.async {
                    if abs(self.brightness - current) >= 0.001 {
                        self.brightness = current
                    }
                }
            }
        }
    }

    private func startPolling() {
        guard getBrightnessFunc != nil else { return }
        workerQueue.async { [weak self] in
            guard let self else { return }
            self.isWorkerPollingAllowed = true
            self.reschedulePollTimerOnWorker()
        }
    }

    private func reschedulePollTimerOnWorker() {
        guard isWorkerPollingAllowed else { return }
        let isBurst = isControlCenterActive || Date() < burstDeadline
        let targetIntervalMs = isBurst ? 120 : 1500
        let leewayMs = isBurst ? 30 : 400
        guard pollTimer == nil || currentPollIntervalMs != targetIntervalMs else { return }

        pollTimer?.cancel()
        currentPollIntervalMs = targetIntervalMs
        let timer = DispatchSource.makeTimerSource(queue: workerQueue)
        timer.schedule(deadline: .now() + .milliseconds(targetIntervalMs), repeating: .milliseconds(targetIntervalMs), leeway: .milliseconds(leewayMs))
        timer.setEventHandler { [weak self] in
            self?.evaluateBrightnessOnWorker()
        }
        timer.resume()
        pollTimer = timer
    }

    private func stopPolling() {
        workerQueue.async { [weak self] in
            self?.isWorkerPollingAllowed = false
            self?.pollTimer?.cancel()
            self?.pollTimer = nil
            self?.currentPollIntervalMs = 0
        }
    }

    private func evaluateBrightnessOnWorker() {
        if !isControlCenterActive && currentPollIntervalMs < 1500 && Date() >= burstDeadline {
            reschedulePollTimerOnWorker()
        }

        guard let current = readCurrentBrightness() else { return }

        // Initial baseline seed
        if lastReportedBrightness < 0 {
            lastReportedBrightness = current
            DispatchQueue.main.async {
                if abs(self.brightness - current) >= 0.001 {
                    self.brightness = current
                }
            }
            return
        }

        let delta = abs(current - lastReportedBrightness)

        if delta >= stepThreshold {
            lastReportedBrightness = current
            burstDeadline = max(burstDeadline, Date().addingTimeInterval(1.5))
            reschedulePollTimerOnWorker()
            DispatchQueue.main.async {
                if abs(self.brightness - current) >= 0.001 {
                    self.brightness = current
                }
                self.brightnessChangeEvent = current
            }
        }
    }
}
