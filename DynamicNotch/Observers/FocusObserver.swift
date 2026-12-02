// FocusObserver.swift
// DynamicNotch / Observers
//
// Observes macOS Do Not Disturb / Focus Mode state transitions across macOS 14 Sonoma,
// macOS 15 Sequoia, and macOS 26 Tahoe.
//
// Detection Architecture
// ──────────────────────
// 1. DistributedNotificationCenter (`_NSDoNotDisturbEnabledNotification` and
//    `_NSDoNotDisturbDisabledNotification`):
//    Posted directly by macOS when Do Not Disturb / Focus mode is toggled ON or OFF.
// 2. Optional Assertions DB (`~/Library/DoNotDisturb/DB/Assertions.json`):
//    Used only when Full Disk Access permits reading the file; never falls back to a
//    synthetic `false` when unreadable, preventing false deactivation events.

import Foundation
import AppKit
import ApplicationServices
import Combine
import notify

final class FocusObserver: ObservableObject, ObserverLifecycleManaging {

    /// Current Focus / Do Not Disturb state (`true` = Focus active).
    @Published private(set) var isFocusActive: Bool = false

    /// Emits only when Focus / Do Not Disturb state changes after initial launch seed.
    @Published private(set) var focusChangeEvent: Bool? = nil

    private var lastKnownFocusState: Bool? = nil
    private var darwinTokens: [Int32] = []
    private var isDistributedRegistered: Bool = false
    private var isLifecycleStarted: Bool = false
    private var isLifecyclePaused: Bool = false
    private let ioQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.focus.io", qos: .utility)
    private var pendingDarwinRefreshWorkItem: DispatchWorkItem?

    private let assertionsURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")

    // MARK: - Init / Deinit

    init(autoStart: Bool = true) {
        isLifecycleStarted = autoStart
        if autoStart {
            attachFocusListeners()
        }
    }

    deinit {
        detachFocusListeners()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            attachFocusListeners()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        detachFocusListeners()
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            detachFocusListeners()
        } else if isLifecycleStarted {
            attachFocusListeners()
        }
    }

    private func attachFocusListeners() {
        if darwinTokens.isEmpty {
            registerDarwinNotifications()
        }
        if !isDistributedRegistered {
            registerDistributedNotifications()
            isDistributedRegistered = true
        }

        // Seed initial state off the main thread from Assertions.json or ControlCenter extras bar.
        ioQueue.async { [weak self] in
            guard let self, let initial = self.readCurrentSystemFocusState() else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                if self.lastKnownFocusState == nil {
                    self.lastKnownFocusState = initial
                }
                self.isFocusActive = initial
            }
        }
    }

    private func detachFocusListeners() {
        pendingDarwinRefreshWorkItem?.cancel()
        pendingDarwinRefreshWorkItem = nil
        for token in darwinTokens {
            notify_cancel(token)
        }
        darwinTokens.removeAll()
        if isDistributedRegistered {
            DistributedNotificationCenter.default().removeObserver(self)
            isDistributedRegistered = false
        }
    }

    // MARK: - 1. Distributed Notification Center (Authoritative Enable / Disable Signals)

    private func registerDistributedNotifications() {
        let dnc = DistributedNotificationCenter.default()

        dnc.addObserver(
            self,
            selector: #selector(handleDNDEnabled(_:)),
            name: NSNotification.Name("_NSDoNotDisturbEnabledNotification"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )

        dnc.addObserver(
            self,
            selector: #selector(handleDNDDisabled(_:)),
            name: NSNotification.Name("_NSDoNotDisturbDisabledNotification"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func handleDNDEnabled(_ notification: Notification) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        publishExplicitState(true)
    }

    @objc private func handleDNDDisabled(_ notification: Notification) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        publishExplicitState(false)
    }

    // MARK: - 2. Darwin Notifications

    private func registerDarwinNotifications() {
        let names = [
            "com.apple.donotdisturb.state.changed",
            "com.apple.focus.state.changed"
        ]

        for name in names {
            var token: Int32 = 0
            let status = notify_register_dispatch(name, &token, ioQueue) { [weak self] _ in
                self?.scheduleDebouncedDarwinRefresh()
            }
            if status == NOTIFY_STATUS_OK {
                darwinTokens.append(token)
            }
        }
    }

    private func scheduleDebouncedDarwinRefresh() {
        pendingDarwinRefreshWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused,
                  let state = self.readCurrentSystemFocusState() else { return }
            self.publishExplicitState(state)
        }
        pendingDarwinRefreshWorkItem = workItem
        ioQueue.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    // MARK: - State Publishing

    private func publishExplicitState(_ newState: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.lastKnownFocusState != newState else { return }
            self.lastKnownFocusState = newState
            self.isFocusActive       = newState
            self.focusChangeEvent    = newState
        }
    }

    /// Refreshes Focus UI state after an interactive toggle using off-main system state readers,
    /// falling back to `!previousState` only when the toggle itself succeeded.
    func refreshStateAfterToggle(
        fallbackToggleFrom previousState: Bool,
        didToggleSucceed: Bool = true,
        emitAlert: Bool
    ) {
        ioQueue.async { [weak self] in
            guard let self else { return }
            let authoritativeState = self.readCurrentSystemFocusState()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let resolvedState: Bool
                if let authoritativeState {
                    resolvedState = authoritativeState
                } else if didToggleSucceed {
                    resolvedState = !previousState
                } else {
                    return
                }
                guard self.lastKnownFocusState != resolvedState || self.isFocusActive != resolvedState else { return }
                self.lastKnownFocusState = resolvedState
                self.isFocusActive       = resolvedState
                if emitAlert {
                    self.focusChangeEvent = resolvedState
                }
            }
        }
    }

    // MARK: - Authoritative & Read-Only System State Readers

    private func readCurrentSystemFocusState() -> Bool? {
        if let assertionsState = readFocusStateFromAssertionsDB() {
            return assertionsState
        }
        return readFocusStateFromMenuBarExtra()
    }

    /// Strictly read-only AX inspection of ControlCenter's menu bar extras; never clicks or opens windows.
    private func readFocusStateFromMenuBarExtra() -> Bool? {
        guard AXIsProcessTrusted(),
              let ccApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.controlcenter").first else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(ccApp.processIdentifier)
        var extrasRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXExtrasMenuBarAttribute as CFString, &extrasRef) == .success,
              let extrasRef,
              CFGetTypeID(extrasRef) == AXUIElementGetTypeID() else {
            return nil
        }

        let extrasBar = extrasRef as! AXUIElement
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(extrasBar, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement],
              !children.isEmpty else {
            return nil
        }

        for item in children {
            var idRef: CFTypeRef?
            let identifier: String
            if AXUIElementCopyAttributeValue(item, kAXIdentifierAttribute as CFString, &idRef) == .success,
               let idStr = idRef as? String {
                identifier = idStr.lowercased()
            } else {
                identifier = ""
            }

            guard identifier.contains("focusmode") else { continue }

            var valueRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(item, kAXValueAttribute as CFString, &valueRef) == .success,
               let number = valueRef as? NSNumber {
                return number.intValue != 0
            }

            for attr in [kAXDescriptionAttribute, kAXTitleAttribute] {
                var textRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(item, attr as CFString, &textRef) == .success,
                   let text = (textRef as? String)?.lowercased(),
                   text.contains("off") || text.contains("kapalı") {
                    return false
                }
            }

            return true
        }

        return false
    }

    // MARK: - Optional Assertions DB Reader

    /// Returns `true` or `false` ONLY if `Assertions.json` is readable on disk;
    /// returns `nil` when inaccessible so we never emit a bogus `false` state.
    private func readFocusStateFromAssertionsDB() -> Bool? {
        guard let data = try? Data(contentsOf: assertionsURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataArray = json["data"] as? [[String: Any]],
              let first = dataArray.first else {
            return nil
        }

        if let records = first["storeAssertionRecords"] as? [Any], !records.isEmpty {
            return true
        }
        return false
    }
}
