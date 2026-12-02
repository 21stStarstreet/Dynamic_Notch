// BluetoothObserver.swift
// DynamicNotch / Observers
//
// Observes classic Bluetooth device connections and disconnections via IOBluetooth.
//
// Why IOBluetooth and not CoreBluetooth?
// ────────────────────────────────────────
// CoreBluetooth is designed for apps that *initiate* BLE connections.  It does
// NOT surface connections made by the system for HID devices (keyboards, mice,
// AirPods, headsets).  IOBluetooth receives those events and does not require
// the app to manage any central/peripheral role.

import Foundation
import IOBluetooth
import IOKit

// MARK: - Bluetooth Event

enum BluetoothEvent {
    case connected(String)      // device name
    case disconnected(String)
}

// MARK: - Observer

final class BluetoothObserver: NSObject, ObservableObject, ObserverLifecycleManaging {

    @Published private(set) var event: BluetoothEvent? = nil

    /// Latest known battery percentage (0…100) keyed by Bluetooth device name.
    @Published private(set) var deviceBatteryPercentages: [String: Int] = [:]

    /// Detailed per-ear + case battery data for AirPods, keyed by device name.
    @Published private(set) var deviceDetailedBatteries: [String: AirPodsBattery] = [:]

    // Strong reference required — IOBluetoothUserNotification retains nothing
    // for us; we must keep the registration alive.
    private var connectRegistration: IOBluetoothUserNotification?
    private var disconnectRegistrations: [String: IOBluetoothUserNotification] = [:]
    private var isLifecycleStarted: Bool = false
    private var isLifecyclePaused: Bool = false

    init(autoStart: Bool = true) {
        super.init()
        isLifecycleStarted = autoStart
        if autoStart {
            startBluetoothNotifications()
        }
    }

    deinit {
        stopBluetoothNotifications()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            startBluetoothNotifications()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        stopBluetoothNotifications()
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            stopBluetoothNotifications()
        } else if isLifecycleStarted {
            startBluetoothNotifications()
        }
    }

    private func startBluetoothNotifications() {
        guard connectRegistration == nil else { return }
        connectRegistration = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceDidConnect(_:device:))
        )
    }

    private func stopBluetoothNotifications() {
        connectRegistration?.unregister()
        connectRegistration = nil
        for reg in disconnectRegistrations.values {
            reg.unregister()
        }
        disconnectRegistrations.removeAll()
    }

    private var inFlightQueries: Set<String> = []
    private var negativeLookupCache: [String: Date] = [:]
    private let negativeCacheTTL: TimeInterval = 30.0

    // MARK: - Public Query & Simulation Support

    func batteryPercentage(for deviceName: String) -> Int? {
        if let cached = deviceBatteryPercentages[deviceName] {
            return cached
        }
        requestBackgroundBatteryLookup(for: deviceName)
        return nil
    }

    /// Returns the detailed AirPods battery (left, right, case) for the given device name.
    func airPodsBattery(for deviceName: String) -> AirPodsBattery {
        deviceDetailedBatteries[deviceName] ?? AirPodsBattery.unknown
    }

    private func requestBackgroundBatteryLookup(for deviceName: String) {
        guard !inFlightQueries.contains(deviceName) else { return }
        if let failedAt = negativeLookupCache[deviceName],
           Date().timeIntervalSince(failedAt) < negativeCacheTTL {
            return
        }
        inFlightQueries.insert(deviceName)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let live = self.resolveBatteryPercentage(for: nil, name: deviceName)

            DispatchQueue.main.async {
                self.inFlightQueries.remove(deviceName)
                if let live {
                    self.negativeLookupCache.removeValue(forKey: deviceName)
                    self.deviceBatteryPercentages[deviceName] = live
                } else {
                    self.negativeLookupCache[deviceName] = Date()
                }
            }
        }
    }

    func setSimulatedBatteryPercentage(_ percentage: Int?, for deviceName: String) {
        negativeLookupCache.removeValue(forKey: deviceName)
        if let percentage {
            deviceBatteryPercentages[deviceName] = min(max(percentage, 0), 100)
        } else {
            deviceBatteryPercentages.removeValue(forKey: deviceName)
        }
    }

    /// Injects simulated detailed AirPods battery data (used by the test menu).
    func setSimulatedDetailedBattery(_ battery: AirPodsBattery, for deviceName: String) {
        deviceDetailedBatteries[deviceName] = battery
    }

    /// Triggers a simulated connection event that notifies all listeners (Notch + AirPods card).
    func debugTriggerConnected(name: String, battery: Int? = nil, detailedBattery: AirPodsBattery? = nil) {
        negativeLookupCache.removeValue(forKey: name)
        if let battery {
            deviceBatteryPercentages[name] = min(max(battery, 0), 100)
        }
        if let detailedBattery {
            deviceDetailedBatteries[name] = detailedBattery
        }
        self.event = .connected(name)
    }

    // MARK: - Callbacks

    @objc private func deviceDidConnect(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        let name = device.name ?? "Bilinmeyen Cihaz"
        let address = device.addressString

        // Filter out background Apple Continuity/Handoff sync devices (iPhone, iPad, Apple Watch)
        guard isUserFacingPeripheral(device, name: name) else {
            return
        }

        // Register for the complementary disconnect event on this *specific* device and store the token.
        let regKey = address ?? name
        if let previousReg = disconnectRegistrations.removeValue(forKey: regKey) {
            previousReg.unregister()
        }
        if let disconnectReg = device.register(
            forDisconnectNotification: self,
            selector: #selector(deviceDidDisconnect(_:device:))
        ) {
            disconnectRegistrations[regKey] = disconnectReg
        }

        // 1. Instant in-memory check (AirPods / Beats selectors on device)
        let immediateBattery  = fastDirectBatteryPercentage(for: device)
        let immediateDetailed = fastDetailedBattery(for: device)

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.negativeLookupCache.removeValue(forKey: name)
            if let immediateBattery {
                self.deviceBatteryPercentages[name] = immediateBattery
            }
            if immediateDetailed.hasAnyData {
                self.deviceDetailedBatteries[name] = immediateDetailed
            }
            self.event = .connected(name)
        }

        // 2. Single combined background pass (avoids duplicate IOKit/plist sweeps)
        if !immediateDetailed.hasAnyData || immediateBattery == nil {
            DispatchQueue.global(qos: .userInitiated).async { [weak self, weak device] in
                guard let self else { return }
                let resolved = self.resolveCombinedBattery(for: device, name: name, address: address)
                DispatchQueue.main.async {
                    if let pct = resolved.percentage {
                        self.deviceBatteryPercentages[name] = pct
                        self.negativeLookupCache.removeValue(forKey: name)
                    }
                    if resolved.detailed.hasAnyData {
                        self.deviceDetailedBatteries[name] = resolved.detailed
                    }
                }
            }
        }

        // 3. AirPods AAP battery telemetry often arrives ~350–500ms after the initial ACL connection.
        // Only run follow-up if detailed battery data is still missing and device remains connected.
        if !immediateDetailed.hasAnyData {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.50) { [weak self, weak device] in
                guard let self, let device, device.isConnected() else { return }
                if self.deviceDetailedBatteries[name]?.hasAnyData == true { return }
                DispatchQueue.global(qos: .userInitiated).async { [weak self, weak device] in
                    guard let self else { return }
                    let delayed = self.resolveCombinedBattery(for: device, name: name, address: address)
                    DispatchQueue.main.async {
                        if let pct = delayed.percentage {
                            self.deviceBatteryPercentages[name] = pct
                            self.negativeLookupCache.removeValue(forKey: name)
                        }
                        if delayed.detailed.hasAnyData {
                            self.deviceDetailedBatteries[name] = delayed.detailed
                        }
                    }
                }
            }
        }
    }

    @objc private func deviceDidDisconnect(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        notification.unregister()
        let name = device.name ?? "Bilinmeyen Cihaz"
        let regKey = device.addressString ?? name
        disconnectRegistrations.removeValue(forKey: regKey)

        // Ignore background devices that were filtered on connect
        guard isUserFacingPeripheral(device, name: name) else {
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.deviceBatteryPercentages.removeValue(forKey: name)
            self.deviceDetailedBatteries.removeValue(forKey: name)
            self.inFlightQueries.remove(name)
            self.negativeLookupCache.removeValue(forKey: name)
            self.event = .disconnected(name)
        }
    }

    // MARK: - Peripheral Device Filtering

    /// Determines whether a Bluetooth connection event represents a physical user accessory
    /// (AirPods, headphones, speakers, mice, keyboards, gamepads) rather than an Apple Continuity
    /// background sync ping from an iPhone, iPad, or Apple Watch.
    private func isUserFacingPeripheral(_ device: IOBluetoothDevice, name: String) -> Bool {
        let lower = name.lowercased()

        // 1. Explicitly ignore background Apple ecosystem devices
        let ignoredKeywords = ["iphone", "ipad", "apple watch", "watch"]
        if ignoredKeywords.contains(where: { lower.contains($0) }) {
            return false
        }

        // 2. Check Bluetooth Major Device Class
        // 0x02 = Phone (Cellular, Smartphone)
        // 0x01 = Computer (Mac, PC)
        let majorClass = (device.classOfDevice >> 8) & 0x1F
        if majorClass == 0x02 || majorClass == 0x01 {
            return false
        }

        // 3. Audio & Peripherals are always welcome (AirPods, Beats, Bose, Sony, Mouse, Keyboard, etc.)
        return isAudioDevice(device, name: name) || isPeripheralDevice(device, name: name)
    }

    private func isAudioDevice(_ device: IOBluetoothDevice, name: String) -> Bool {
        let majorClass = (device.classOfDevice >> 8) & 0x1F
        if majorClass == 0x04 {
            return true // Audio/Video Major Class (avoids SDP query)
        }

        let lower = name.lowercased()
        let audioKeywords = [
            "airpods", "beats", "bose", "sony", "galaxy", "samsung",
            "buds", "earbuds", "headphones", "headset", "speaker",
            "soundbar", "audio", "pixel", "jbl", "anker", "soundcore",
            "earphone", "earphones", "huawei", "redmi", "xiaomi",
            "sennheiser", "shure", "jabra", "marshall", "b&o", "kulaklık", "hoparlör"
        ]
        if audioKeywords.contains(where: { lower.contains($0) }) {
            return true
        }

        let audioServiceUUID = IOBluetoothSDPUUID(uuid16: 0x110B) // A2DP Audio Sink
        let headsetServiceUUID = IOBluetoothSDPUUID(uuid16: 0x1108) // Headset
        let handsfreeServiceUUID = IOBluetoothSDPUUID(uuid16: 0x111E) // Handsfree

        if device.getServiceRecord(for: audioServiceUUID) != nil ||
           device.getServiceRecord(for: headsetServiceUUID) != nil ||
           device.getServiceRecord(for: handsfreeServiceUUID) != nil {
            return true
        }

        return false
    }

    private func isPeripheralDevice(_ device: IOBluetoothDevice, name: String) -> Bool {
        let majorClass = (device.classOfDevice >> 8) & 0x1F
        if majorClass == 0x05 {
            return true // Peripheral Major Class (avoids SDP query)
        }

        let lower = name.lowercased()
        let peripheralKeywords = [
            "mouse", "keyboard", "trackpad", "controller", "gamepad",
            "dualsense", "xbox", "klavye", "fare"
        ]
        if peripheralKeywords.contains(where: { lower.contains($0) }) {
            return true
        }

        let hidServiceUUID = IOBluetoothSDPUUID(uuid16: 0x1124) // Human Interface Device
        if device.getServiceRecord(for: hidServiceUUID) != nil {
            return true
        }

        return false
    }


    // MARK: - Multi-Source Battery Percentage Extraction

    private func fastDirectBatteryPercentage(for device: IOBluetoothDevice) -> Int? {
        let singleSelectors = ["batteryPercentSingle", "batteryPercentCombined"]
        for selName in singleSelectors {
            let sel = NSSelectorFromString(selName)
            if device.responds(to: sel),
               let val = device.value(forKey: selName) as? Int,
               (1...100).contains(val) {
                return val
            }
        }

        let leftSel  = NSSelectorFromString("batteryPercentLeft")
        let rightSel = NSSelectorFromString("batteryPercentRight")
        var earValues: [Int] = []
        if device.responds(to: leftSel),
           let l = device.value(forKey: "batteryPercentLeft") as? Int,
           (1...100).contains(l) {
            earValues.append(l)
        }
        if device.responds(to: rightSel),
           let r = device.value(forKey: "batteryPercentRight") as? Int,
           (1...100).contains(r) {
            earValues.append(r)
        }
        if !earValues.isEmpty {
            return earValues.min()
        }

        return nil
    }

    /// Extracts per-ear + case battery directly from IOBluetooth selectors.
    /// This is fast (no IOKit iteration) and suitable for the connect-time fast path.
    private func fastDetailedBattery(for device: IOBluetoothDevice) -> AirPodsBattery {
        func intVal(_ key: String) -> Int? {
            let sel = NSSelectorFromString(key)
            guard device.responds(to: sel),
                  let v = device.value(forKey: key) as? Int,
                  (1...100).contains(v) else { return nil }
            return v
        }

        let left      = intVal("batteryPercentLeft")
        let right     = intVal("batteryPercentRight")
        let caseLevel = intVal("batteryPercentCase") ?? intVal("chargingCaseBattery")

        return AirPodsBattery(left: left, right: right, caseLevel: caseLevel)
    }

    /// Resolves both percentage and detailed battery in a single pass to prevent duplicate IORegistry sweeps.
    private func resolveCombinedBattery(
        for device: IOBluetoothDevice?,
        name: String,
        address: String? = nil
    ) -> (percentage: Int?, detailed: AirPodsBattery) {
        var fastSingle = device.flatMap { fastDirectBatteryPercentage(for: $0) }
        let fastDetailed = device.map { fastDetailedBattery(for: $0) } ?? .unknown

        if fastDetailed.hasAnyData {
            if fastSingle == nil {
                let earValues = [fastDetailed.left, fastDetailed.right].compactMap { $0 }
                fastSingle = earValues.min()
            }
            return (fastSingle, fastDetailed)
        }

        if let fastSingle {
            return (fastSingle, AirPodsBattery(left: fastSingle, right: fastSingle, caseLevel: nil))
        }

        if let resolved = resolveBatteryPercentage(for: device, name: name, address: address) {
            return (resolved, AirPodsBattery(left: resolved, right: resolved, caseLevel: nil))
        }

        return (nil, .unknown)
    }

    /// Multi-source resolution that tries IOKit + plist after selector fallback.
    func resolveDetailedBattery(
        for device: IOBluetoothDevice?,
        name: String,
        address: String? = nil
    ) -> AirPodsBattery {
        // Try fast path first
        if let device {
            let fast = fastDetailedBattery(for: device)
            if fast.hasAnyData { return fast }
        }

        // Fall back to the combined percentage as a proxy (shows in both L and R)
        if let combined = resolveBatteryPercentage(for: device, name: name, address: address) {
            return AirPodsBattery(left: combined, right: combined, caseLevel: nil)
        }

        return .unknown
    }

    /// Resolves the battery percentage (1…100) for a connected `IOBluetoothDevice` by checking:
    /// 1. `IOBluetoothDevice` Objective-C battery selectors (`batteryPercentSingle`, `batteryPercentCombined`, L/R)
    /// 2. IOKit `IORegistry` (`AppleDeviceManagementHIDEventService` & Bluetooth HID services)
    /// 3. `/Library/Preferences/com.apple.Bluetooth.plist` (`DeviceCache`)
    func resolveBatteryPercentage(for device: IOBluetoothDevice?, name: String, address: String? = nil) -> Int? {
        if let device, let direct = fastDirectBatteryPercentage(for: device) {
            return direct
        }

        let devAddress = address ?? device?.addressString

        // 2. IOKit IORegistry lookup
        if let ioKitVal = fetchBatteryPercentageFromIOKit(matchingName: name, address: devAddress) {
            return ioKitVal
        }

        // 3. System Bluetooth Preferences Cache (/Library/Preferences/com.apple.Bluetooth.plist)
        if let plistVal = fetchBatteryPercentageFromBluetoothPlist(address: devAddress, name: name) {
            return plistVal
        }

        return nil
    }

    private func fetchBatteryPercentageFromIOKit(matchingName: String, address: String?) -> Int? {
        let targetNameLower = matchingName.lowercased()
        let normalizedTargetAddr = address?
            .lowercased()
            .replacingOccurrences(of: "-", with: ":")

        let serviceNames = ["AppleDeviceManagementHIDEventService", "IOHIDEventService"]
        for serviceName in serviceNames {
            var iterator: io_iterator_t = 0
            let result = IOServiceGetMatchingServices(
                kIOMainPortDefault,
                IOServiceMatching(serviceName),
                &iterator
            )
            guard result == KERN_SUCCESS else { continue }

            var service = IOIteratorNext(iterator)
            var foundPct: Int? = nil

            while service != 0 {
                let current = service
                var unmanagedProps: Unmanaged<CFMutableDictionary>?
                if IORegistryEntryCreateCFProperties(
                    current,
                    &unmanagedProps,
                    kCFAllocatorDefault,
                    0
                ) == KERN_SUCCESS,
                let dict = unmanagedProps?.takeRetainedValue() as? [String: Any] {
                    let product = (dict["Product"] as? String)?.lowercased() ?? ""
                    let devAddr = (dict["DeviceAddress"] as? String)?
                        .lowercased()
                        .replacingOccurrences(of: "-", with: ":") ?? ""

                    let nameMatches = !targetNameLower.isEmpty && !product.isEmpty &&
                        (product.contains(targetNameLower) || targetNameLower.contains(product))
                    let addrMatches = normalizedTargetAddr != nil && !devAddr.isEmpty && devAddr == normalizedTargetAddr

                    if (nameMatches || addrMatches), let pct = extractBatteryInt(from: dict) {
                        foundPct = pct
                        IOObjectRelease(current)
                        break
                    }
                }

                IOObjectRelease(current)
                service = IOIteratorNext(iterator)
            }

            IOObjectRelease(iterator)

            if let foundPct {
                return foundPct
            }
        }

        return nil
    }

    private func fetchBatteryPercentageFromBluetoothPlist(address: String?, name: String) -> Int? {
        let plistPath = "/Library/Preferences/com.apple.Bluetooth.plist"
        guard let root = NSDictionary(contentsOfFile: plistPath) as? [String: Any],
              let deviceCache = root["DeviceCache"] as? [String: [String: Any]] else {
            return nil
        }

        if let address {
            let hyphenKey = address.lowercased().replacingOccurrences(of: ":", with: "-")
            for (key, entry) in deviceCache where key.lowercased() == hyphenKey {
                if let pct = extractBatteryInt(from: entry) {
                    return pct
                }
            }
        }

        let targetLower = name.lowercased()
        for (_, entry) in deviceCache {
            let entryName = ((entry["Name"] as? String) ?? (entry["displayName"] as? String) ?? "").lowercased()
            if !entryName.isEmpty && (entryName == targetLower || entryName.contains(targetLower)) {
                if let pct = extractBatteryInt(from: entry) {
                    return pct
                }
            }
        }

        return nil
    }

    private func extractBatteryInt(from dict: [String: Any]) -> Int? {
        for key in ["BatteryPercent", "BatteryPercentSingle", "BatteryPercentCombined"] {
            if let v = dict[key] as? Int, (1...100).contains(v) {
                return v
            }
        }

        var earLevels: [Int] = []
        if let left = dict["BatteryPercentLeft"] as? Int, (1...100).contains(left) {
            earLevels.append(left)
        }
        if let right = dict["BatteryPercentRight"] as? Int, (1...100).contains(right) {
            earLevels.append(right)
        }
        if !earLevels.isEmpty {
            return earLevels.min()
        }

        return nil
    }
}
