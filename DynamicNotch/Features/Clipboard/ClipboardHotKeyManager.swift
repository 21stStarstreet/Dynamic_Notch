// ClipboardHotKeyManager.swift
// DynamicNotch / Features / Clipboard
//
// Apple-grade global keyboard shortcut manager for the Dynamic Notch Clipboard History.
// Listens for Command (Cmd) key held cleanly alone for >= 2.0 seconds
// (and Option + Shift + V as an instant global Carbon hotkey).
//
// Cancellation Guarantees:
// ────────────────────────
// While Command is held down, ANY concurrent user action immediately cancels and latches
// the current hold session so releasing the other key/modifier/button while keeping Cmd
// pressed NEVER re-arms or misfires:
// • Any key press (.keyDown / media .systemDefined) — via NSEvent monitors AND HID session
//   age checks (`CGEventSource.secondsSinceLastEventType`), so shortcuts in other apps,
//   Cmd+Tab App Switcher, Cmd+Space Spotlight, and Secure Input fields cancel reliably even
//   without Accessibility privileges.
// • Any extra modifier (.shift, .option, .control, .function), CapsLock toggle, or second Cmd key.
// • Any mouse click, drag, held mouse button (`NSEvent.pressedMouseButtons`), trackpad/mouse
//   scroll (ignoring inert momentum coasting), or trackpad gesture (pinch/swipe/rotate).
// • Active application switches (e.g. Cmd+Tab), menu tracking, or pasteboard changes (Cmd+C/X).
// • Hardware modifier verification (`CGEventSource.flagsState`) ensures dropped key-up events
//   never cause phantom triggers after Cmd was physically released.

import AppKit
import Carbon
import CoreGraphics

final class ClipboardHotKeyManager {

    var onTrigger: (() -> Void)?

    private let requiredHoldDuration: TimeInterval = 2.0

    private static let cancelMonitorMask: NSEvent.EventTypeMask = [
        .keyDown,
        .systemDefined,
        .leftMouseDown,
        .rightMouseDown,
        .otherMouseDown,
        .leftMouseDragged,
        .rightMouseDragged,
        .otherMouseDragged,
        .scrollWheel,
        .magnify,
        .swipe,
        .rotate
    ]

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var activeCancelGlobalMonitor: Any?
    private var activeCancelLocalMonitor: Any?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var menuObserver: NSObjectProtocol?
    private var carbonHotKeyToken: GlobalHotKeyToken?

    // MARK: - Cmd Hold Session State (Main Thread Only)

    private var holdTriggerWorkItem: DispatchWorkItem?
    private var isCommandKeyPhysicallyDown: Bool = false
    private var hasCancelledOrTriggeredCurrentHold: Bool = false
    private var holdStartTimestamp: TimeInterval = 0
    private var initialCommandKeyCode: UInt16 = 0
    private var initialCapsLockActive: Bool = false
    private var initialPasteboardChangeCount: Int = 0
    private var initialFrontmostPID: pid_t?

    @MainActor
    init(onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        setupMonitors()
        setupWorkspaceAndMenuObservers()
        setupCarbonHotKeys()
    }

    deinit {
        if let gm = globalMonitor {
            NSEvent.removeMonitor(gm)
        }
        if let lm = localMonitor {
            NSEvent.removeMonitor(lm)
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let menuObserver {
            NotificationCenter.default.removeObserver(menuObserver)
        }
        if let token = carbonHotKeyToken {
            Task { @MainActor in
                GlobalHotKeyCenter.shared.unregister(token)
            }
        }
        if let gm = activeCancelGlobalMonitor {
            NSEvent.removeMonitor(gm)
        }
        if let lm = activeCancelLocalMonitor {
            NSEvent.removeMonitor(lm)
        }
        holdTriggerWorkItem?.cancel()
    }

    @MainActor
    func tearDown() {
        if let gm = globalMonitor {
            NSEvent.removeMonitor(gm)
            globalMonitor = nil
        }
        if let lm = localMonitor {
            NSEvent.removeMonitor(lm)
            localMonitor = nil
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        if let menuObserver {
            NotificationCenter.default.removeObserver(menuObserver)
            self.menuObserver = nil
        }
        if let token = carbonHotKeyToken {
            GlobalHotKeyCenter.shared.unregister(token)
            carbonHotKeyToken = nil
        }
        removeCancelMonitors()
        cancelHoldTriggerWorkItem()
        resetSessionOnCommandRelease()
    }

    // MARK: - Carbon HotKey Registration (Option + Shift + V)

    @MainActor
    private func setupCarbonHotKeys() {
        carbonHotKeyToken = GlobalHotKeyCenter.shared.register(
            keyCode: UInt32(kVK_ANSI_V),
            modifiers: UInt32(optionKey | shiftKey)
        ) { [weak self] in
            guard let self else { return }
            self.invalidateCurrentCommandHold()
            self.onTrigger?()
        }
    }

    // MARK: - NSEvent Global & Local Monitors

    private func setupMonitors() {
        // Permanent monitors strictly observe `.flagsChanged` so scrolling, mouse drags,
        // gestures, and everyday typing never wake DynamicNotch via WindowServer IPC.
        if globalMonitor == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.evaluateFlagsChanged(event)
            }
        }

        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.evaluateFlagsChanged(event)
                return event
            }
        }
    }

    private func installCancelMonitors() {
        if activeCancelGlobalMonitor == nil {
            activeCancelGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: Self.cancelMonitorMask) { [weak self] event in
                self?.handleCancelEvent(event)
            }
        }

        if activeCancelLocalMonitor == nil {
            activeCancelLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.cancelMonitorMask) { [weak self] event in
                self?.handleCancelEvent(event)
                return event
            }
        }
    }

    private func removeCancelMonitors() {
        if let gm = activeCancelGlobalMonitor {
            NSEvent.removeMonitor(gm)
            activeCancelGlobalMonitor = nil
        }
        if let lm = activeCancelLocalMonitor {
            NSEvent.removeMonitor(lm)
            activeCancelLocalMonitor = nil
        }
    }

    private func setupWorkspaceAndMenuObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let activateObs = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.invalidateCurrentCommandHold()
        }
        let sleepObs = wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.invalidateCurrentCommandHold()
        }
        let resignSessionObs = wsCenter.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.invalidateCurrentCommandHold()
        }
        workspaceObservers = [activateObs, sleepObs, resignSessionObs]

        menuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.invalidateCurrentCommandHold()
        }
    }

    // MARK: - Event Handling

    private func handleCancelEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown:
            invalidateCurrentCommandHold()

        case .systemDefined:
            // Subtype 8 = NX_SUBTYPE_AUX_CONTROL_BUTTONS (media, brightness, Fn hardware keys)
            if event.subtype.rawValue == 8 {
                invalidateCurrentCommandHold()
            }

        case .leftMouseDown, .rightMouseDown, .otherMouseDown,
             .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            invalidateCurrentCommandHold()

        case .scrollWheel:
            // Ignore passive inertial trackpad momentum after fingers already lifted before Cmd press
            if event.momentumPhase.isEmpty {
                let hasActiveTouch = !event.phase.isEmpty
                let hasDiscreteWheelDelta = abs(event.scrollingDeltaY) > 0.15
                    || abs(event.scrollingDeltaX) > 0.15
                    || abs(event.deltaY) > 0.05
                    || abs(event.deltaX) > 0.05
                if hasActiveTouch || hasDiscreteWheelDelta {
                    invalidateCurrentCommandHold()
                }
            }

        case .magnify, .swipe, .rotate:
            invalidateCurrentCommandHold()

        default:
            break
        }
    }

    private func evaluateFlagsChanged(_ event: NSEvent) {
        let activeModifiers = event.modifierFlags.intersection([.command, .control, .option, .shift, .function])
        let hasCommand = activeModifiers.contains(.command)
        let isOnlyCommand = (activeModifiers == .command)
        let capsLockActive = event.modifierFlags.contains(.capsLock)

        guard hasCommand else {
            // All Command keys have been released — reset state for a future clean hold.
            resetSessionOnCommandRelease()
            return
        }

        if isCommandKeyPhysicallyDown {
            // Command was already held down: ANY additional modifier, CapsLock toggle, second Cmd key,
            // or pressed mouse button cancels this entire hold until Command is completely released.
            let isOtherCommandKey = (event.keyCode == 54 || event.keyCode == 55) && event.keyCode != initialCommandKeyCode
            if !isOnlyCommand
                || capsLockActive != initialCapsLockActive
                || isOtherCommandKey
                || NSEvent.pressedMouseButtons != 0 {
                invalidateCurrentCommandHold()
            }
            return
        }

        // Fresh Command press transition
        isCommandKeyPhysicallyDown = true
        initialCommandKeyCode = event.keyCode
        initialCapsLockActive = capsLockActive

        // Must be pure Command with no other modifiers and no mouse buttons currently pressed
        guard isOnlyCommand, NSEvent.pressedMouseButtons == 0 else {
            hasCancelledOrTriggeredCurrentHold = true
            return
        }

        startFreshHoldSession()
    }

    // MARK: - Hold Lifecycle & HID Validation

    private func startFreshHoldSession() {
        hasCancelledOrTriggeredCurrentHold = false
        holdStartTimestamp = CACurrentMediaTime()
        initialPasteboardChangeCount = NSPasteboard.general.changeCount
        initialFrontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        cancelHoldTriggerWorkItem()
        installCancelMonitors()

        let work = DispatchWorkItem { [weak self] in
            self?.evaluateHoldCompletion()
        }
        holdTriggerWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + requiredHoldDuration, execute: work)
    }

    private func invalidateCurrentCommandHold() {
        cancelHoldTriggerWorkItem()
        removeCancelMonitors()
        if isCommandKeyPhysicallyDown {
            hasCancelledOrTriggeredCurrentHold = true
        }
    }

    private func resetSessionOnCommandRelease() {
        cancelHoldTriggerWorkItem()
        removeCancelMonitors()
        isCommandKeyPhysicallyDown = false
        hasCancelledOrTriggeredCurrentHold = false
        holdStartTimestamp = 0
        initialCommandKeyCode = 0
        initialFrontmostPID = nil
    }

    private func cancelHoldTriggerWorkItem() {
        holdTriggerWorkItem?.cancel()
        holdTriggerWorkItem = nil
    }

    private func evaluateHoldCompletion() {
        cancelHoldTriggerWorkItem()
        removeCancelMonitors()

        guard isCommandKeyPhysicallyDown, !hasCancelledOrTriggeredCurrentHold else {
            return
        }

        let elapsed = CACurrentMediaTime() - holdStartTimestamp

        // 1. Live hardware/session modifier verification (prevents missed key-up/modifier events)
        let cgFlags = CGEventSource.flagsState(.combinedSessionState)
        guard cgFlags.contains(.maskCommand) else {
            resetSessionOnCommandRelease()
            return
        }

        let disallowedCGFlags: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]
        if (cgFlags.rawValue & disallowedCGFlags.rawValue) != 0
            || cgFlags.contains(.maskAlphaShift) != initialCapsLockActive {
            invalidateCurrentCommandHold()
            return
        }

        // 2. Concurrent mouse click/drag verification
        if NSEvent.pressedMouseButtons != 0 {
            invalidateCurrentCommandHold()
            return
        }

        // 3. App switch or pasteboard mutation (e.g. Cmd+Tab, Spotlight, Cmd+C in Secure Input)
        if NSPasteboard.general.changeCount != initialPasteboardChangeCount {
            invalidateCurrentCommandHold()
            return
        }
        if let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           let initialFrontmostPID,
           frontPID != initialFrontmostPID {
            invalidateCurrentCommandHold()
            return
        }

        // 4. Session-wide HID activity check since Cmd press (catches global keyDown / clicks / drags
        //    even when Accessibility permission is disabled or WindowServer consumes the key event)
        if hasConcurrentHIDInputSinceHoldStart(elapsed: elapsed) {
            invalidateCurrentCommandHold()
            return
        }

        // 5. Trigger only if clean pure Command hold reached required duration
        if elapsed >= requiredHoldDuration - 0.02 {
            hasCancelledOrTriggeredCurrentHold = true
            onTrigger?()
        }
    }

    private func hasConcurrentHIDInputSinceHoldStart(elapsed: TimeInterval) -> Bool {
        // Give a 6ms slack margin for HID-to-RunLoop dispatch jitter around initial Cmd down
        guard elapsed > 0.015 else { return false }
        let threshold = elapsed - 0.006

        let monitoredTypes: [CGEventType] = [
            .keyDown,
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged
        ]

        for eventType in monitoredTypes {
            let age = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: eventType)
            if age >= 0 && age < threshold {
                return true
            }
        }
        return false
    }
}
