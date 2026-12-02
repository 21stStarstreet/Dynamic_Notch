// HotspotManager.swift
// DynamicNotch / Features / Hotspot
//
// Apple-grade coordinator monitoring Personal Hotspot connectivity (iPhone / iPad)
// via CoreWLAN, Continuity Bluetooth LE signals, and IOKit.
// Manages real-time battery tracking, low-battery warning alerts, and Live Activities.

import Foundation
import CoreWLAN
import IOBluetooth
import Network
import Combine
import SwiftUI

@MainActor
final class HotspotManager: ObservableObject, ObserverLifecycleManaging {

    static let shared = HotspotManager()

    // MARK: - Published State

    @Published private(set) var currentHotspot: HotspotItem? = nil
    @Published private(set) var isConnectedToHotspot: Bool = false
    @Published private(set) var currentWifiSSID: String? = nil

    /// Callback invoked when tethered device battery drops into low (≤20%) or critical (≤10%) thresholds
    var onLowBatteryAlertTriggered: ((HotspotItem) -> Void)?

    // MARK: - Private State

    private let hotspotQueue = DispatchQueue(label: "com.dynamicnotch.hotspot.worker", qos: .utility)
    private var pollTimer: AnyCancellable?
    private var workspaceCancellables = Set<AnyCancellable>()
    private var alertedThresholds: Set<Int> = []
    private var simulatedHotspot: HotspotItem? = nil
    private var isRefreshInFlight: Bool = false
    private var needsFollowUpRefresh: Bool = false
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false

    // MARK: - Preferences

    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "showHotspotBattery") as? Bool ?? true
    }

    // MARK: - Initialization

    private init() {
        UserDefaults.standard.removeObject(forKey: "hotspotCustomBatteryLevel")
        setupDisplaySleepObservers()
        startMonitoring()
    }

    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if workspaceCancellables.isEmpty {
            setupDisplaySleepObservers()
        }
        if !isLifecyclePaused {
            startMonitoring()
        }
    }

    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        updateTelemetryPolling(active: false)
        workspaceCancellables.removeAll()
        if currentHotspot != nil {
            currentHotspot = nil
        }
        if isConnectedToHotspot {
            isConnectedToHotspot = false
        }
        alertedThresholds.removeAll()
    }

    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            updateTelemetryPolling(active: false)
        } else if isLifecycleStarted {
            refreshHotspotState()
        }
    }

    private func setupDisplaySleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.publisher(for: NSWorkspace.screensDidSleepNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateTelemetryPolling(active: false)
            }
            .store(in: &workspaceCancellables)

        wsCenter.publisher(for: NSWorkspace.screensDidWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.refreshHotspotState()
            }
            .store(in: &workspaceCancellables)
    }

    // MARK: - Network & Hotspot Monitoring

    func startMonitoring() {
        updateTelemetryPolling(active: false)
        refreshHotspotState()
    }

    private func updateTelemetryPolling(active: Bool) {
        if active && isLifecycleStarted && !isLifecyclePaused {
            guard pollTimer == nil else { return }
            // Only poll battery/RSSI telemetry while an actual hardware hotspot is active
            pollTimer = Timer.publish(every: 20.0, tolerance: 5.0, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in
                    self?.refreshHotspotState()
                }
        } else {
            pollTimer?.cancel()
            pollTimer = nil
        }
    }

    private func finishRefreshCycle(isRealHotspotActive: Bool) {
        updateTelemetryPolling(active: isRealHotspotActive)
        isRefreshInFlight = false
        if needsFollowUpRefresh {
            needsFollowUpRefresh = false
            refreshHotspotState()
        }
    }

    func refreshHotspotState() {
        guard isLifecycleStarted && !isLifecyclePaused && isEnabled else {
            updateTelemetryPolling(active: false)
            if (!isLifecycleStarted || !isEnabled), (isConnectedToHotspot || currentHotspot != nil) {
                currentHotspot = nil
                isConnectedToHotspot = false
                alertedThresholds.removeAll()
            }
            return
        }

        if isRefreshInFlight {
            needsFollowUpRefresh = true
            return
        }
        isRefreshInFlight = true

        hotspotQueue.async { [weak self] in
            guard let self else { return }
            guard let iface = CWWiFiClient.shared().interface() else {
                DispatchQueue.main.async {
                    if self.currentWifiSSID != nil {
                        self.currentWifiSSID = nil
                    }
                    if let sim = self.simulatedHotspot {
                        if self.currentHotspot != sim {
                            self.currentHotspot = sim
                        }
                        if !self.isConnectedToHotspot {
                            self.isConnectedToHotspot = true
                        }
                    } else if self.isConnectedToHotspot || self.currentHotspot != nil {
                        self.currentHotspot = nil
                        self.isConnectedToHotspot = false
                        self.alertedThresholds.removeAll()
                    }
                    self.finishRefreshCycle(isRealHotspotActive: false)
                }
                return
            }

            // 1. FIRST PRIORITY: Live Apple CoreWLAN Tether Device (Instant Hotspot)
            if let tether = self.getTetherDeviceInfo(from: iface) {
                let name = tether.deviceName ?? "iPhone"
                DispatchQueue.main.async {
                    guard self.isEnabled else {
                        self.finishRefreshCycle(isRealHotspotActive: false)
                        return
                    }
                    self.simulatedHotspot = nil // Real live hardware detected!
                    self.applyHotspotTelemetry(
                        deviceName: name,
                        battery: tether.batteryLife,
                        signalBars: tether.signalBars,
                        cellularType: tether.cellularType
                    )
                    self.finishRefreshCycle(isRealHotspotActive: true)
                }
                return
            }

            // 2. SECOND PRIORITY: Check currently joined network (SSID / lastNetworkJoined / CoreWLAN/SCDynamicStore)
            var networkSSID = iface.ssid()
            var isNetworkHotspot = false

            if networkSSID == nil || networkSSID?.isEmpty == true || networkSSID == "<redacted>" {
                let selLast = Selector(("lastNetworkJoined"))
                if iface.responds(to: selLast),
                   let net = iface.perform(selLast)?.takeUnretainedValue() as? CWNetwork {
                    networkSSID = net.ssid
                    isNetworkHotspot = Self.safeKVCValue(on: net, key: "isPersonalHotspot") as? Bool ?? false
                }
            }

            if networkSSID == nil || networkSSID?.isEmpty == true || networkSSID == "<redacted>" {
                let fallbackSSID = NetworkObserver.queryCurrentSSID(allowSubprocessFallback: false)
                if !fallbackSSID.isEmpty {
                    networkSSID = fallbackSSID
                }
            }

            if networkSSID == "<redacted>" || networkSSID?.isEmpty == true {
                networkSSID = nil
            }

            if let currentSSID = networkSSID, !currentSSID.isEmpty {
                let isHotspot = isNetworkHotspot || self.checkIsPersonalHotspot(interface: iface, ssid: currentSSID)
                if isHotspot {
                    let deviceName = self.sanitizeDeviceName(from: currentSSID)
                    let battery = self.resolveDeviceBattery(for: deviceName, interface: iface)
                    let signal = self.estimateSignalBars(from: iface.rssiValue())

                    DispatchQueue.main.async {
                        guard self.isEnabled else {
                            self.finishRefreshCycle(isRealHotspotActive: false)
                            return
                        }
                        if self.currentWifiSSID != currentSSID {
                            self.currentWifiSSID = currentSSID
                        }
                        self.simulatedHotspot = nil
                        self.applyHotspotTelemetry(
                            deviceName: deviceName,
                            battery: battery,
                            signalBars: signal,
                            cellularType: nil
                        )
                        self.finishRefreshCycle(isRealHotspotActive: true)
                    }
                    return
                }
            }

            DispatchQueue.main.async {
                if self.currentWifiSSID != networkSSID {
                    self.currentWifiSSID = networkSSID
                }
                // 3. THIRD PRIORITY: If user explicitly triggered a debug simulation bench, preserve it
                if let sim = self.simulatedHotspot {
                    if self.currentHotspot != sim {
                        self.currentHotspot = sim
                    }
                    if !self.isConnectedToHotspot {
                        self.isConnectedToHotspot = true
                    }
                    self.finishRefreshCycle(isRealHotspotActive: false)
                    return
                }

                // 4. No active hotspot connection
                if self.isConnectedToHotspot || self.currentHotspot != nil {
                    self.currentHotspot = nil
                    self.isConnectedToHotspot = false
                    self.alertedThresholds.removeAll()
                }
                self.finishRefreshCycle(isRealHotspotActive: false)
            }
        }
    }

    private func applyHotspotTelemetry(
        deviceName: String,
        battery: Int?,
        signalBars: Int?,
        cellularType: String?
    ) {
        if let existing = currentHotspot, existing.deviceName == deviceName, existing.isConnected {
            var updated = existing
            updated.batteryLevel = battery
            updated.signalBars = signalBars
            updated.cellularType = cellularType
            if existing != updated {
                self.currentHotspot = updated
            }
            if !self.isConnectedToHotspot {
                self.isConnectedToHotspot = true
            }
            checkBatteryThresholds(for: updated)
        } else {
            let newHotspot = HotspotItem(
                id: UUID().uuidString,
                deviceName: deviceName,
                batteryLevel: battery,
                isCharging: false,
                cellularType: cellularType,
                signalBars: signalBars,
                connectedDate: Date(),
                isConnected: true
            )
            self.currentHotspot = newHotspot
            self.isConnectedToHotspot = true
            self.alertedThresholds.removeAll()
            checkBatteryThresholds(for: newHotspot)
        }
    }

    // MARK: - Tether Device Extraction via CoreWLAN SPI

    private struct TetherDeviceInfo {
        var deviceName: String?
        var batteryLife: Int?
        var signalBars: Int?
        var cellularType: String?
    }

    nonisolated private static func safeKVCValue(on object: AnyObject, key: String) -> Any? {
        guard let nsObj = object as? NSObject else { return nil }
        let selector = NSSelectorFromString(key)
        guard nsObj.responds(to: selector) else { return nil }
        return nsObj.value(forKey: key)
    }

    nonisolated private func getTetherDeviceInfo(from interface: CWInterface) -> TetherDeviceInfo? {
        var tetherObj: NSObject? = nil
        let candidateSelectors = [
            "lastTetherDeviceJoined",
            "tetherDevice",
            "currentTetherDevice"
        ]
        for selName in candidateSelectors {
            let sel = Selector((selName))
            if interface.responds(to: sel),
               let obj = interface.perform(sel)?.takeUnretainedValue() as? NSObject {
                tetherObj = obj
                break
            }
        }
        guard let obj = tetherObj else { return nil }

        let name = (Self.safeKVCValue(on: obj, key: "deviceName") as? String) ?? "iPhone"
        var battery: Int? = nil
        for key in ["batteryLife", "batteryPercent", "batteryPercentage", "batteryLevel", "battery"] {
            if battery != nil { break }
            if let bNum = Self.safeKVCValue(on: obj, key: key) as? NSNumber {
                let dVal = bNum.doubleValue
                if dVal > 1.0 && dVal <= 100.0 {
                    battery = Int(dVal)
                } else if dVal > 0.0 && dVal <= 1.0 {
                    battery = Int(dVal * 100.0)
                } else if dVal == 0.0 {
                    battery = 0
                }
            }
        }

        var signal: Int? = nil
        if let sNum = Self.safeKVCValue(on: obj, key: "signalStrength") as? NSNumber {
            signal = max(1, min(4, sNum.intValue))
        }

        var cellular: String? = nil
        if let typeNum = Self.safeKVCValue(on: obj, key: "networkType") as? NSNumber {
            switch typeNum.intValue {
            case 2: cellular = "5G"
            case 1: cellular = "LTE"
            default: cellular = "5G"
            }
        }

        return TetherDeviceInfo(deviceName: name, batteryLife: battery, signalBars: signal, cellularType: cellular)
    }

    // MARK: - Hotspot Detection Logic

    nonisolated private func checkIsPersonalHotspot(interface: CWInterface, ssid: String) -> Bool {
        // 1. Direct Apple Vendor Information Element inspection (OUI: 00:17:F2)
        if let cached = interface.cachedScanResults() {
            for network in cached where network.ssid == ssid {
                if let isPH = Self.safeKVCValue(on: network, key: "isPersonalHotspot") as? Bool, isPH {
                    return true
                }
                if let ieData = network.informationElementData {
                    let appleOUI = Data([0x00, 0x17, 0xF2])
                    if ieData.range(of: appleOUI) != nil {
                        return true
                    }
                }
            }
        }

        // 2. Apple Device Naming Heuristics (e.g. "Mustafa’s iPhone", "iPad", "iPhone (2)")
        let lower = ssid.lowercased()
        if lower.contains("iphone") || lower.contains("ipad") {
            return true
        }

        return false
    }

    nonisolated private func sanitizeDeviceName(from ssid: String) -> String {
        return ssid.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private func resolveDeviceBattery(for deviceName: String, interface: CWInterface) -> Int? {
        // IOBluetooth paired devices check (CoreWLAN tether device was already checked by caller)
        if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
            let targetLower = deviceName.lowercased()
            for dev in paired {
                if let devName = dev.name?.lowercased(),
                   (devName == targetLower || devName.contains(targetLower) || targetLower.contains(devName)) {
                    if let val = Self.safeKVCValue(on: dev, key: "batteryPercentSingle") as? Int,
                       (1...100).contains(val) {
                        return val
                    }
                }
            }
        }

        // If telemetry is not actively broadcast or unavailable, return nil (visualized honestly as %--)
        return nil
    }

    nonisolated private func estimateSignalBars(from rssi: Int) -> Int {
        if rssi >= -60 { return 4 }
        if rssi >= -70 { return 3 }
        if rssi >= -80 { return 2 }
        return 1
    }

    private func checkBatteryThresholds(for hotspot: HotspotItem) {
        if hotspot.isCriticalBattery && !alertedThresholds.contains(10) {
            alertedThresholds.insert(10)
            onLowBatteryAlertTriggered?(hotspot)
        } else if hotspot.isLowBattery && !alertedThresholds.contains(20) {
            alertedThresholds.insert(20)
            onLowBatteryAlertTriggered?(hotspot)
        }
    }

    // MARK: - Simulation Bench (Debug / Test only)

    func setCustomBatteryLevel(_ level: Int?) {
        if let level, (1...100).contains(level) {
            UserDefaults.standard.set(level, forKey: "hotspotCustomBatteryLevel")
        } else {
            UserDefaults.standard.removeObject(forKey: "hotspotCustomBatteryLevel")
        }
        if var current = currentHotspot {
            current.batteryLevel = level
            self.currentHotspot = current
        }
    }

    func simulateHotspot(
        deviceName: String = "iPhone",
        batteryLevel: Int? = nil,
        cellularType: String? = nil,
        signalBars: Int? = nil,
        connectedDate: Date? = nil
    ) -> HotspotItem {
        let item = HotspotItem(
            deviceName: deviceName,
            batteryLevel: batteryLevel,
            isCharging: false,
            cellularType: cellularType,
            signalBars: signalBars,
            connectedDate: connectedDate,
            isConnected: true
        )
        self.simulatedHotspot = item
        self.currentHotspot = item
        self.isConnectedToHotspot = true
        return item
    }

    func simulateHotspotUnknownBattery() -> HotspotItem {
        return simulateHotspot(
            deviceName: "iPhone",
            batteryLevel: nil,
            cellularType: nil,
            signalBars: nil,
            connectedDate: nil
        )
    }

    func simulateLowBattery(batteryLevel: Int = 15) -> HotspotItem {
        let item = HotspotItem(
            deviceName: "iPhone",
            batteryLevel: batteryLevel,
            isCharging: false,
            cellularType: nil,
            signalBars: nil,
            connectedDate: Date(),
            isConnected: true
        )
        self.simulatedHotspot = item
        self.currentHotspot = item
        self.isConnectedToHotspot = true
        return item
    }

    func clearSimulation() {
        self.simulatedHotspot = nil
        self.currentHotspot = nil
        self.isConnectedToHotspot = false
        self.alertedThresholds.removeAll()
        updateTelemetryPolling(active: false)
        refreshHotspotState()
    }
}
