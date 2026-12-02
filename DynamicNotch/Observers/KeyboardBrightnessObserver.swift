// KeyboardBrightnessObserver.swift
// DynamicNotch / Observers
//
// Apple-grade Keyboard Backlight hardware observer and controller.
// Interfaces directly with Apple's private CoreBrightness framework (KeyboardBrightnessClient)
// to observe and control keyboard illumination across Apple Silicon and Intel MacBooks.
//
// Features:
// ─────────
// • Zero Privileges: Direct in-process dynamic linking via dlopen/dlsym; zero root/daemon needed.
// • Hardware Discovery: Automatically resolves keyboard backlight hardware IDs via copyKeyboardBacklightIDs.
// • Smart Intent Filtering: Distinguishes genuine user adjustments (Control Center, keys) from sensor micro-drifts.
// • System Illumination Key Interception: Listens to NX_KEYTYPE_ILLUMINATION_UP / DOWN system-defined events.
// • Exact Apple 16-Step Scale: Provides stepUp / stepDown quantized to 0.0625 (or 0.015625 fine steps).

import AppKit
import Combine
import CoreGraphics

final class KeyboardBrightnessObserver: ObservableObject, ObserverLifecycleManaging {

    // MARK: - Published Properties

    /// Current keyboard brightness (0.0 … 1.0).
    @Published private(set) var brightness: Float = 0.5

    /// Emits only on genuine user brightness changes (never on app launch).
    @Published private(set) var brightnessChangeEvent: Float? = nil

    // MARK: - CoreBrightness Types & Handles

    private var clientInstance: AnyObject?
    private var keyboardID: UInt64?

    private typealias GetBrightnessFunc = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightnessFunc = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private var getBrightnessFunc: GetBrightnessFunc?
    private var setBrightnessFunc: SetBrightnessFunc?
    private var getBrightnessSel: Selector?
    private var setBrightnessSel: Selector?

    // MARK: - Monitoring & Polling

    private let workerQueue = DispatchQueue(label: "com.dynamicnotch.keyboardbrightness.worker", qos: .utility)
    private let xpcLock = NSLock()
    private var pollTimer: DispatchSourceTimer?
    private var currentPollIntervalMs: Int = 0
    private var isControlCenterActive: Bool = false
    private var burstDeadline: Date = .distantPast
    private var systemKeyMonitorGlobal: Any?
    private var systemKeyMonitorLocal: Any?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lastReportedBrightness: Float = -1.0
    private var lastSyncedWorkerBrightness: Float = -1.0
    private var consecutiveNilReads: Int = 0
    private var lastManualChangeTime: Date = .distantPast
    private var lastHapticTime: Date = .distantPast
    private var lastSetDispatchTime: CFAbsoluteTime = 0
    private var pendingSetBrightness: Float?
    private var pendingSetWorkItem: DispatchWorkItem?
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false
    private var isWorkerPollingAllowed: Bool = true

    /// Threshold for detecting deliberate user changes from Control Center (0.045 ≈ 4.5%).
    /// Ambient light sensor (ALS) micro-drifts transition continuously in micro-steps (< 0.015 per 80ms sample).
    /// Intentional slider drags in Control Center or keypresses jump by >= 0.045 in a single sample.
    private let manualAdjustmentThreshold: Float = 0.045

    // MARK: - Init / Deinit

    init(autoStart: Bool = true) {
        isLifecycleStarted = autoStart
        guard autoStart else { return }
        loadCoreBrightness()
        if getBrightnessFunc != nil, clientInstance != nil {
            seedInitialBrightness()
            startPolling()
        }
        attachMonitorsAndObservers()
    }

    deinit {
        pollTimer?.cancel()
        pollTimer = nil
        pendingSetWorkItem?.cancel()
        pendingSetWorkItem = nil
        detachMonitorsAndObservers()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if clientInstance == nil || getBrightnessFunc == nil {
            loadCoreBrightness()
        }
        attachMonitorsAndObservers()
        if !isLifecyclePaused, getBrightnessFunc != nil, clientInstance != nil {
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
        } else if isLifecycleStarted, getBrightnessFunc != nil, clientInstance != nil {
            seedInitialBrightness()
            startPolling()
        }
    }

    private func attachMonitorsAndObservers() {
        if workspaceObservers.isEmpty {
            setupDisplaySleepObservers()
        }
        if systemKeyMonitorGlobal == nil && systemKeyMonitorLocal == nil {
            setupSystemIlluminationKeyMonitor()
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

    private func loadCoreBrightness() {
        guard clientInstance == nil else { return }
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil else {
            return
        }

        guard let kbcClass = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return
        }

        let client = kbcClass.init()
        self.clientInstance = client

        // Discover Keyboard Backlight ID dynamically from hardware
        let copySel = NSSelectorFromString("copyKeyboardBacklightIDs")
        if client.responds(to: copySel),
           let unmanaged = client.perform(copySel),
           let ids = unmanaged.takeRetainedValue() as? [NSNumber],
           let firstID = ids.first {
            self.keyboardID = firstID.uint64Value
        } else {
            // Default fallback hardware ID on MacBooks
            self.keyboardID = 1
        }

        let getSel = NSSelectorFromString("brightnessForKeyboard:")
        if client.responds(to: getSel) {
            let imp = client.method(for: getSel)
            self.getBrightnessFunc = unsafeBitCast(imp, to: GetBrightnessFunc.self)
            self.getBrightnessSel = getSel
        }

        let setSel = NSSelectorFromString("setBrightness:forKeyboard:")
        if client.responds(to: setSel) {
            let imp = client.method(for: setSel)
            self.setBrightnessFunc = unsafeBitCast(imp, to: SetBrightnessFunc.self)
            self.setBrightnessSel = setSel
        }
    }

    // MARK: - Reading & Writing

    func readCurrentBrightness() -> Float? {
        if clientInstance == nil {
            loadCoreBrightness()
        }
        guard let client = clientInstance,
              let kbID = keyboardID,
              let getFunc = getBrightnessFunc,
              let sel = getBrightnessSel else {
            return nil
        }

        xpcLock.lock()
        let val = getFunc(client, sel, kbID)
        xpcLock.unlock()
        guard val >= 0.0 else { return nil }
        return max(0.0, min(1.0, val))
    }

    func setBrightness(_ newBrightness: Float) {
        if clientInstance == nil {
            loadCoreBrightness()
        }
        guard clientInstance != nil,
              keyboardID != nil,
              setBrightnessFunc != nil,
              setBrightnessSel != nil else {
            return
        }

        let clamped = max(0.0, min(1.0, newBrightness))

        let updateUI = {
            if abs(self.brightness - clamped) >= 0.002 {
                self.brightness = clamped
            }
            self.brightnessChangeEvent = clamped
            let now = Date()
            if now.timeIntervalSince(self.lastHapticTime) >= 0.045 {
                self.lastHapticTime = now
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            }
        }
        if Thread.isMainThread {
            updateUI()
        } else {
            DispatchQueue.main.async(execute: updateUI)
        }

        workerQueue.async { [weak self] in
            guard let self else { return }
            self.lastManualChangeTime = Date()
            self.burstDeadline = max(self.burstDeadline, Date().addingTimeInterval(2.5))
            self.pendingSetBrightness = clamped

            let now = CFAbsoluteTimeGetCurrent()
            let elapsed = now - self.lastSetDispatchTime
            if elapsed >= 0.016 {
                self.flushPendingBrightnessOnWorker()
            } else if self.pendingSetWorkItem == nil {
                let delay = max(0.001, 0.016 - elapsed)
                let work = DispatchWorkItem { [weak self] in
                    self?.flushPendingBrightnessOnWorker()
                }
                self.pendingSetWorkItem = work
                self.workerQueue.asyncAfter(deadline: .now() + delay, execute: work)
            }
        }
    }

    private func flushPendingBrightnessOnWorker() {
        pendingSetWorkItem?.cancel()
        pendingSetWorkItem = nil
        guard let target = pendingSetBrightness,
              let client = clientInstance,
              let kbID = keyboardID,
              let setFunc = setBrightnessFunc,
              let sel = setBrightnessSel else {
            return
        }
        pendingSetBrightness = nil
        lastSetDispatchTime = CFAbsoluteTimeGetCurrent()

        xpcLock.lock()
        let success = setFunc(client, sel, target, kbID)
        xpcLock.unlock()
        if success {
            lastReportedBrightness = target
            lastSyncedWorkerBrightness = target
            lastManualChangeTime = Date()
        }
        reschedulePollTimerOnWorker()
    }

    // MARK: - Apple 16-Step Quantized Stepping

    /// Steps brightness up by 1/16th (0.0625) or 1/64th (0.015625) fine step.
    func stepUp(fine: Bool = false) {
        let step: Float = fine ? 0.015625 : 0.0625
        let current = brightness
        setBrightness(min(1.0, current + step))
    }

    /// Steps brightness down by 1/16th (0.0625) or 1/64th (0.015625) fine step.
    func stepDown(fine: Bool = false) {
        let step: Float = fine ? 0.015625 : 0.0625
        let current = brightness
        setBrightness(max(0.0, current - step))
    }

    // MARK: - Seed & Polling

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
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused,
                  self.getBrightnessFunc != nil, self.clientInstance != nil else { return }
            self.seedInitialBrightness()
            self.startPolling()
        }
        let activateObs = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.setControlCenterActive(app?.bundleIdentifier == "com.apple.controlcenter")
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

    private func setControlCenterActive(_ active: Bool) {
        guard getBrightnessFunc != nil, clientInstance != nil,
              isLifecycleStarted && !isLifecyclePaused else { return }
        workerQueue.async { [weak self] in
            guard let self, self.isWorkerPollingAllowed, self.isControlCenterActive != active else { return }
            self.isControlCenterActive = active
            self.reschedulePollTimerOnWorker()
        }
    }

    private func seedInitialBrightness() {
        workerQueue.async { [weak self] in
            guard let self else { return }
            if let current = self.readCurrentBrightness() {
                self.lastReportedBrightness = current
                self.lastSyncedWorkerBrightness = current
                DispatchQueue.main.async {
                    if abs(self.brightness - current) >= 0.002 {
                        self.brightness = current
                    }
                }
            }
        }
    }

    private func startPolling() {
        guard getBrightnessFunc != nil, clientInstance != nil else { return }
        workerQueue.async { [weak self] in
            guard let self else { return }
            self.isWorkerPollingAllowed = true
            self.consecutiveNilReads = 0
            self.reschedulePollTimerOnWorker()
        }
    }

    private func reschedulePollTimerOnWorker() {
        guard isWorkerPollingAllowed else { return }
        let isBurst = isControlCenterActive || Date() < burstDeadline
        let targetIntervalMs = isBurst ? 150 : 1500
        let leewayMs = isBurst ? 35 : 400
        guard pollTimer == nil || currentPollIntervalMs != targetIntervalMs else { return }

        pollTimer?.cancel()
        currentPollIntervalMs = targetIntervalMs
        let timer = DispatchSource.makeTimerSource(queue: workerQueue)
        timer.schedule(deadline: .now() + .milliseconds(targetIntervalMs), repeating: .milliseconds(targetIntervalMs), leeway: .milliseconds(leewayMs))
        timer.setEventHandler { [weak self] in
            self?.pollBrightnessOnWorker()
        }
        timer.resume()
        pollTimer = timer
    }

    private func stopPolling() {
        workerQueue.async { [weak self] in
            self?.isWorkerPollingAllowed = false
            self?.pendingSetWorkItem?.cancel()
            self?.pendingSetWorkItem = nil
            self?.pollTimer?.cancel()
            self?.pollTimer = nil
            self?.currentPollIntervalMs = 0
        }
    }

    private func pollBrightnessOnWorker() {
        if !isControlCenterActive && currentPollIntervalMs < 1500 && Date() >= burstDeadline {
            reschedulePollTimerOnWorker()
        }

        guard let current = readCurrentBrightness() else {
            consecutiveNilReads += 1
            if consecutiveNilReads >= 20 {
                pollTimer?.cancel()
                pollTimer = nil
                currentPollIntervalMs = 0
            }
            return
        }
        consecutiveNilReads = 0

        // Initial baseline seed
        if lastReportedBrightness < 0 {
            lastReportedBrightness = current
            lastSyncedWorkerBrightness = current
            DispatchQueue.main.async {
                if abs(self.brightness - current) >= 0.002 {
                    self.brightness = current
                }
            }
            return
        }

        let delta = abs(current - lastReportedBrightness)
        lastReportedBrightness = current

        // Suppress poller while user is actively adjusting via keys or DynamicNotch
        // to prevent feedback loops while hardware LED ramps.
        guard Date().timeIntervalSince(lastManualChangeTime) > 0.6 else { return }

        // SMART INTENT FILTER:
        // Ambient Light Sensor (ALS) transitions and micro-drifts happen continuously
        // with small sample-to-sample deltas (< 0.045 per sample).
        // If delta is below 0.045, it is an automatic sensor adjustment -> keep silent, do not pop up HUD!
        guard delta >= manualAdjustmentThreshold else {
            if abs(current - lastSyncedWorkerBrightness) >= 0.002 {
                lastSyncedWorkerBrightness = current
                DispatchQueue.main.async {
                    if abs(self.brightness - current) >= 0.002 {
                        self.brightness = current
                    }
                }
            }
            return
        }

        // Significant jump (>= 4.5% in 100ms) indicates deliberate user interaction (e.g. Control Center slider)
        lastSyncedWorkerBrightness = current
        DispatchQueue.main.async {
            if abs(self.brightness - current) >= 0.002 {
                self.brightness = current
            }
            self.brightnessChangeEvent = current
        }
    }

    // MARK: - Media Illumination Key Monitor

    private func setupSystemIlluminationKeyMonitor() {
        let handleEvent: (NSEvent) -> Void = { [weak self] event in
            guard event.subtype.rawValue == 8 else { return } // 8 = NX_SUBTYPE_AUX_CONTROL_BUTTONS
            let data1 = event.data1
            let keyCode = Int32((data1 & 0xFFFF0000) >> 16)
            let keyFlags = (data1 & 0x0000FFFF)
            let keyState = (keyFlags & 0xFF00) >> 8
            let isKeyDown = keyState == 0x0A

            guard isKeyDown else { return }

            let isFine = event.modifierFlags.contains(.option) && event.modifierFlags.contains(.shift)

            // 21 = Illumination Up, 22 = Illumination Down
            if keyCode == 21 {
                DispatchQueue.main.async {
                    guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                    self.stepUp(fine: isFine)
                }
            } else if keyCode == 22 {
                DispatchQueue.main.async {
                    guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                    self.stepDown(fine: isFine)
                }
            }
        }

        // Global monitor for when other apps have focus
        systemKeyMonitorGlobal = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { event in
            handleEvent(event)
        }

        // Local monitor for when DynamicNotch itself is key
        systemKeyMonitorLocal = NSEvent.addLocalMonitorForEvents(matching: .systemDefined) { event in
            handleEvent(event)
            return event
        }
    }
}
