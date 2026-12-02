// AlertPriorityQueue.swift
// DynamicNotch / Core / Notch
//
// Pending alert queue and engagement-aware deferred alert buffer with expiry management.

import Foundation

struct DeferredAlert {
    var alert: NotchState.ContentType
    var expiry: Date
}

struct AlertPriorityQueue {
    private(set) var alertQueue: [NotchState.ContentType] = []
    private(set) var deferredAlerts: [DeferredAlert] = []

    /// How long a deferred alert stays relevant after it arrived (seconds).
    let deferredAlertLifetime: TimeInterval = 6.0

    var isEmpty: Bool { alertQueue.isEmpty }
    var hasDeferredAlerts: Bool { !deferredAlerts.isEmpty }

    mutating func popNextAlert() -> NotchState.ContentType? {
        guard !alertQueue.isEmpty else { return nil }
        return alertQueue.removeFirst()
    }

    mutating func appendAlerts(_ alerts: [NotchState.ContentType]) {
        alertQueue.append(contentsOf: alerts)
    }

    mutating func enqueueDeferred(_ alert: NotchState.ContentType, now: Date = Date()) {
        let entry = DeferredAlert(alert: alert, expiry: now.addingTimeInterval(deferredAlertLifetime))
        if let idx = deferredAlerts.firstIndex(where: { $0.alert.kindIdentifier == alert.kindIdentifier }) {
            deferredAlerts[idx] = entry
        } else {
            deferredAlerts.append(entry)
        }
    }

    mutating func pruneExpiredDeferredAlerts(now: Date = Date()) {
        deferredAlerts.removeAll { $0.expiry <= now }
    }

    mutating func drainReadyDeferredAlerts(now: Date = Date()) -> [NotchState.ContentType] {
        pruneExpiredDeferredAlerts(now: now)
        let ready = deferredAlerts.map(\.alert)
        deferredAlerts.removeAll()
        return ready
    }

    mutating func removeAlerts(where predicate: (NotchState.ContentType) -> Bool) {
        alertQueue.removeAll(where: predicate)
        deferredAlerts.removeAll { predicate($0.alert) }
    }

    mutating func clearAll() {
        alertQueue.removeAll()
        deferredAlerts.removeAll()
    }
}
