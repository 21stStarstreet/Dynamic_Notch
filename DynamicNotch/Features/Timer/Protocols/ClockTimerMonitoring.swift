// ClockTimerMonitoring.swift
// DynamicNotch / Features / Timer / Protocols

import Foundation

protocol ClockTimerMonitoring: AnyObject {
    var onSnapshotChange: ((ClockTimerSnapshot?) -> Void)? { get set }

    func startMonitoring()
    func stopMonitoring()
    func stopMonitoringSynchronously()
}

extension ClockTimerMonitoring {
    func stopMonitoringSynchronously() {
        stopMonitoring()
    }
}
