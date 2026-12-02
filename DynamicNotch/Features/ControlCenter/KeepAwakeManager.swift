// KeepAwakeManager.swift
// DynamicNotch / Features / ControlCenter
//
// Keep Awake (IOPMAssertion Caffeinate) Manager.

import SwiftUI
import AppKit
import Combine
import IOKit.pwr_mgt

@MainActor
final class KeepAwakeManager: ObservableObject {

    static let shared = KeepAwakeManager()

    @Published private(set) var isActive: Bool = false
    @Published private(set) var expiresAt: Date? = nil
    @Published private(set) var selectedDurationMinutes: Int? = nil

    private nonisolated(unsafe) var assertionID: IOPMAssertionID = 0
    private nonisolated(unsafe) var hasAssertion: Bool = false
    private var expirationWorkItem: DispatchWorkItem?

    private init() {}

    deinit {
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
        }
    }

    func toggle() {
        if isActive {
            deactivate()
        } else {
            activate(durationMinutes: selectedDurationMinutes)
        }
    }

    func selectDuration(_ minutes: Int?) {
        if isActive && selectedDurationMinutes == minutes {
            deactivate()
        } else {
            activate(durationMinutes: minutes)
        }
    }

    func activate(durationMinutes: Int?) {
        expirationWorkItem?.cancel()
        expirationWorkItem = nil

        if !hasAssertion {
            var newID: IOPMAssertionID = 0
            let reason = "DynamicNotch Keep Awake" as CFString
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &newID
            )
            guard result == kIOReturnSuccess else { return }
            assertionID = newID
            hasAssertion = true
        }

        isActive = true
        selectedDurationMinutes = durationMinutes

        if let minutes = durationMinutes, minutes > 0 {
            let interval = TimeInterval(minutes * 60)
            expiresAt = Date().addingTimeInterval(interval)
            let workItem = DispatchWorkItem { [weak self] in
                self?.deactivate()
            }
            expirationWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: workItem)
        } else {
            expiresAt = nil
        }

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func deactivate() {
        expirationWorkItem?.cancel()
        expirationWorkItem = nil

        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            hasAssertion = false
        }

        isActive = false
        expiresAt = nil
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func statusSubtitle(at now: Date = Date()) -> String {
        guard isActive else { return "Kapalı" }
        guard let expiresAt else { return "Süresiz Açık" }

        let remainingMinutes = max(1, Int(ceil(expiresAt.timeIntervalSince(now) / 60.0)))
        if remainingMinutes >= 60 {
            let h = remainingMinutes / 60
            let m = remainingMinutes % 60
            return m == 0 ? "\(h) sa kaldı" : "\(h)s \(m)d"
        }
        return "\(remainingMinutes) dk kaldı"
    }
}
