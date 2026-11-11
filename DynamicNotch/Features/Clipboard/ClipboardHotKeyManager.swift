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
    private let watchdogPollInterval: TimeInterval = 0.06

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var menuObserver: NSObjectProtocol?
    private var carbonHotKeyRefOptShiftV: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    // MARK: - Cmd Hold Session State (Main Thread Only)

    private var watchdogTimer: Timer?
    private var isCommandKeyPhysicallyDown: Bool = false
    private var hasCancelledOrTriggeredCurrentHold: Bool = false
    private var holdStartTimestamp: TimeInterval = 0
    private var initialCommandKeyCode: UInt16 = 0
    private var initialCapsLockActive: Bool = false
    private var initialPasteboardChangeCount: Int = 0
    private var initialFrontmostPID: pid_t?

    init(onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        setupMonitors()
        setupWorkspaceAndMenuObservers()
        setupCarbonHotKeys()
    }

    deinit {
        tearDown()
    }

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
        if let hk = carbonHotKeyRefOptShiftV {
            UnregisterEventHotKey(hk)
            carbonHotKeyRefOptShiftV = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        stopWatchdogTimer()
        resetSessionOnCommandRelease()
    }

    // MARK: - Carbon HotKey Registration (Option + Shift + V)

    private func setupCarbonHotKeys() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData = userData, let event = event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if err == noErr && hotKeyID.signature == OSType(0x444E4348) {
                    let manager = Unmanaged<ClipboardHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                    DispatchQueue.main.async {
                        manager.invalidateCurrentCommandHold()
                        manager.onTrigger?()
                    }
                    return noErr
                }
                return OSStatus(eventNotHandledErr)
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )

        guard status == noErr else { return }

        // Register Option + Shift + V (Signature 'DNCH', ID 2)
        let hotKeyIDShift = EventHotKeyID(signature: OSType(0x444E4348), id: 2)
        let optionShiftModifiers = UInt32(optionKey | shiftKey)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            optionShiftModifiers,
            hotKeyIDShift,
            GetApplicationEventTarget(),
            0,
            &carbonHotKeyRefOptShiftV
        )
    }

    // MARK: - NSEvent Global & Local Monitors

    private func setupMonitors() {
        let mask: NSEvent.EventTypeMask = [
            .flagsChanged,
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

        if globalMonitor == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                self?.handleEvent(event)
            }
        }

        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                self?.handleEvent(event)
                return event
            }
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

    private func handleEvent(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            evaluateFlagsChanged(event)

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

        stopWatchdogTimer()
        let timer = Timer(
            timeInterval: watchdogPollInterval,
            repeats: true
        ) { [weak self] _ in
            self?.evaluateWatchdogTick()
        }
        watchdogTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func invalidateCurrentCommandHold() {
        stopWatchdogTimer()
        if isCommandKeyPhysicallyDown {
            hasCancelledOrTriggeredCurrentHold = true
        }
    }

    private func resetSessionOnCommandRelease() {
        stopWatchdogTimer()
        isCommandKeyPhysicallyDown = false
        hasCancelledOrTriggeredCurrentHold = false
        holdStartTimestamp = 0
        initialCommandKeyCode = 0
        initialFrontmostPID = nil
    }

    private func stopWatchdogTimer() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
    }

    private func evaluateWatchdogTick() {
        guard isCommandKeyPhysicallyDown, !hasCancelledOrTriggeredCurrentHold else {
            stopWatchdogTimer()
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
        if elapsed >= requiredHoldDuration {
            hasCancelledOrTriggeredCurrentHold = true
            stopWatchdogTimer()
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
