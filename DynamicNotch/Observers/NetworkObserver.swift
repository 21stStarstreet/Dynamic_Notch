// NetworkObserver.swift
// DynamicNotch / Observers
//
// Monitors Wi-Fi and VPN connectivity changes via Network.framework,
// CoreWLAN CWEventDelegate, CoreLocation TCC activation, and SCDynamicStore.
//
// Engineering details
// ───────────────────
// • NWPathMonitor immediately invokes pathUpdateHandler once upon start() with
//   the current network state. We treat that first invocation as our baseline
//   seed (`hasSeededInitialState = false`) so the app does not flash a fake
//   "Wi-Fi Bağlandı" alert every time it starts up.
// • Subsequent path updates are diffed against the previous state to emit
//   precise transition events (.wifiConnected, .wifiDisconnected, .vpnConnected).
// • Since macOS Sonoma (14.0+) / Sequoia (15.0+), CWWiFiClient.ssid() requires
//   Location Services permission AND an active CoreLocation/TCC session wake.
//   We verify Location authorization, trigger a brief 1.5s location wake pulse,
//   monitor CoreWLAN SSID/BSSID/link/power events, and resolve SSID across
//   multiple authentic system sources without falling back to unrelated saved lists.

import Foundation
import Network
import CoreWLAN
import CoreLocation
import SystemConfiguration
import AppKit
import Darwin

enum NetworkEvent: Equatable {
    case wifiConnected(String)
    case wifiDisconnected
    case vpnConnected(tunnelName: String, connectedDate: Date)
    case noInternet
    case internetRestored
}

final class NetworkObserver: NSObject, ObservableObject, CLLocationManagerDelegate, CWEventDelegate, ObserverLifecycleManaging {

    @Published private(set) var hasInternetConnection: Bool          = true
    @Published private(set) var isConnectedToWifi:     Bool          = false
    @Published private(set) var wifiSSID:              String        = ""
    @Published private(set) var isVPNActive:           Bool          = false
    @Published private(set) var vpnConnectedDate:      Date?         = nil
    @Published private(set) var vpnTunnelName:         String        = ""
    @Published private(set) var event:                 NetworkEvent? = nil

    private var monitor: NWPathMonitor?
    private let queue   = DispatchQueue(
        label: "com.nutreon.dynamicnotch.network",
        qos:   .utility
    )

    private let locationManager = CLLocationManager()
    private var locationPulseStopWorkItem: DispatchWorkItem? = nil
    private var ssidRetryWorkItem: DispatchWorkItem? = nil
    private var pendingSSIDRefreshWorkItem: DispatchWorkItem? = nil
    private var noInternetDebounceWorkItem: DispatchWorkItem? = nil
    private var pendingEmitEvent: Bool = false
    private var workspaceObservers: [NSObjectProtocol] = []
    private var defaultCenterObservers: [NSObjectProtocol] = []

    private var hasSeededInitialState: Bool = false
    private var wasInternetConnected:  Bool = true
    private var isLifecycleStarted:    Bool = true
    private var isLifecyclePaused:     Bool = false

    private static let subprocessFallbackLock = NSLock()
    private static var lastSubprocessQueryDate: Date = .distantPast
    private static var lastSubprocessCachedSSID: String? = nil
    private static let subprocessCooldown: TimeInterval = 15.0

    init(autoStart: Bool = true) {
        super.init()
        isLifecycleStarted = autoStart
        guard autoStart else { return }
        setupLocationAuthorization(allowPrompt: true)
        setupCoreWLANMonitoring()
        setupLifecycleObservers()
        startMonitoring()
    }

    deinit {
        stopAllMonitoring()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            hasSeededInitialState = false
            setupLocationAuthorization(allowPrompt: !NotchOnboardingManager.shared.isOnboardingActive)
            setupCoreWLANMonitoring()
            setupLifecycleObservers()
            startMonitoring()
        }
    }

    @MainActor
    func requestLocationAuthorizationIfNeeded() {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        guard !NotchOnboardingManager.shared.isOnboardingActive else { return }
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        stopAllMonitoring()
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            locationPulseStopWorkItem?.cancel()
            locationPulseStopWorkItem = nil
            ssidRetryWorkItem?.cancel()
            ssidRetryWorkItem = nil
            pendingSSIDRefreshWorkItem?.cancel()
            pendingSSIDRefreshWorkItem = nil
            noInternetDebounceWorkItem?.cancel()
            noInternetDebounceWorkItem = nil
            locationManager.stopUpdatingLocation()
            stopCoreWLANMonitoring()
        } else if isLifecycleStarted {
            setupCoreWLANMonitoring()
            setupLifecycleObservers()
            if monitor == nil {
                hasSeededInitialState = false
                startMonitoring()
            } else {
                reconcileMonitorPath()
                refreshSSIDIfNeeded(emitEventIfChanged: false)
            }
        }
    }

    private func stopCoreWLANMonitoring() {
        let client = CWWiFiClient.shared()
        client.delegate = nil
        let eventTypes: [CWEventType] = [
            .ssidDidChange,
            .bssidDidChange,
            .linkDidChange,
            .powerDidChange,
            .modeDidChange
        ]
        for eventType in eventTypes {
            try? client.stopMonitoringEvent(with: eventType)
        }
    }

    private func stopAllMonitoring() {
        monitor?.cancel()
        monitor = nil
        locationPulseStopWorkItem?.cancel()
        locationPulseStopWorkItem = nil
        ssidRetryWorkItem?.cancel()
        ssidRetryWorkItem = nil
        pendingSSIDRefreshWorkItem?.cancel()
        pendingSSIDRefreshWorkItem = nil
        noInternetDebounceWorkItem?.cancel()
        noInternetDebounceWorkItem = nil
        locationManager.stopUpdatingLocation()
        stopCoreWLANMonitoring()
        for token in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
        workspaceObservers.removeAll()
        for token in defaultCenterObservers {
            NotificationCenter.default.removeObserver(token)
        }
        defaultCenterObservers.removeAll()
    }

    // MARK: - CoreLocation Lifecycle & TCC Activation

    private func isLocationAuthorized(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedAlways || status == .authorized || status.rawValue == 3 || status.rawValue == 4
    }

    private func setupLocationAuthorization(allowPrompt: Bool = true) {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers

        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            if allowPrompt {
                locationManager.requestWhenInUseAuthorization()
            }
        } else if isLocationAuthorized(status) {
            wakeLocationSessionForCoreWLAN()
        }
    }

    private func wakeLocationSessionForCoreWLAN() {
        let performWake = { [weak self] in
            guard let self else { return }
            self.locationPulseStopWorkItem?.cancel()
            self.locationManager.startUpdatingLocation()
            let stopItem = DispatchWorkItem { [weak self] in
                self?.locationManager.stopUpdatingLocation()
            }
            self.locationPulseStopWorkItem = stopItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: stopItem)
        }

        if Thread.isMainThread {
            performWake()
        } else {
            DispatchQueue.main.async(execute: performWake)
        }
    }

    private func stopLocationPulse() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.locationPulseStopWorkItem?.cancel()
            self.locationPulseStopWorkItem = nil
            self.locationManager.stopUpdatingLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if isLocationAuthorized(status) {
            wakeLocationSessionForCoreWLAN()
            refreshSSIDIfNeeded(emitEventIfChanged: hasSeededInitialState)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        stopLocationPulse()
        refreshSSIDIfNeeded()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        stopLocationPulse()
        if isLocationAuthorized(manager.authorizationStatus) {
            refreshSSIDIfNeeded()
        }
    }

    // MARK: - CoreWLAN CWEventDelegate & Lifecycle Monitoring

    private func setupCoreWLANMonitoring() {
        let client = CWWiFiClient.shared()
        client.delegate = self
        let eventTypes: [CWEventType] = [
            .ssidDidChange,
            .bssidDidChange,
            .linkDidChange,
            .powerDidChange,
            .modeDidChange
        ]
        for eventType in eventTypes {
            try? client.startMonitoringEvent(with: eventType)
        }
    }

    private func setupLifecycleObservers() {
        guard workspaceObservers.isEmpty && defaultCenterObservers.isEmpty else { return }
        let wakeToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
            self.refreshSSIDIfNeeded(emitEventIfChanged: false)
        }
        workspaceObservers.append(wakeToken)

        let activeToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
            self.refreshSSIDIfNeeded(emitEventIfChanged: false)
        }
        defaultCenterObservers.append(activeToken)
    }

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        refreshSSIDIfNeeded(emitEventIfChanged: true)
    }

    func bssidDidChangeForWiFiInterface(withName interfaceName: String) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        refreshSSIDIfNeeded(emitEventIfChanged: true)
    }

    func linkDidChangeForWiFiInterface(withName interfaceName: String) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        refreshSSIDIfNeeded(emitEventIfChanged: true)
        Task { @MainActor in
            HotspotManager.shared.refreshHotspotState()
        }
    }

    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }
        refreshSSIDIfNeeded(emitEventIfChanged: true)
        Task { @MainActor in
            HotspotManager.shared.refreshHotspotState()
        }
    }

    // MARK: - SSID Multi-Source Resolution

    private static func cleanedSSID(_ candidate: String?) -> String? {
        guard let raw = candidate else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lower = trimmed.lowercased()
        let rejectedExact: Set<String> = ["<redacted>", "null", "(null)", "n/a", "none", "off"]
        if rejectedExact.contains(lower) ||
           lower.contains("<redacted>") ||
           lower.contains("not associated") ||
           lower.contains("error") {
            return nil
        }
        return trimmed
    }

    static func queryActiveWiFiInterfaceName() -> String {
        if let iface = CWWiFiClient.shared().interface()?.interfaceName, !iface.isEmpty {
            return iface
        }
        if let firstIface = CWWiFiClient.shared().interfaces()?.first?.interfaceName, !firstIface.isEmpty {
            return firstIface
        }
        return "en0"
    }

    func activeWiFiInterfaceName() -> String {
        Self.queryActiveWiFiInterfaceName()
    }

    func resolveCurrentSSID(allowSubprocessFallback: Bool = true, forceSubprocess: Bool = false) -> String {
        Self.queryCurrentSSID(allowSubprocessFallback: allowSubprocessFallback, forceSubprocess: forceSubprocess)
    }

    static func queryCurrentSSID(allowSubprocessFallback: Bool = true, forceSubprocess: Bool = false) -> String {
        let ifaceName = queryActiveWiFiInterfaceName()
        let sharedClient = CWWiFiClient.shared()

        // Collect unique candidate CWInterface instances without opening fresh XPC connections
        var candidateInterfaces: [CWInterface] = []
        var seenPointers = Set<ObjectIdentifier>()
        let rawInterfaces: [CWInterface?] = [
            sharedClient.interface(),
            sharedClient.interface(withName: ifaceName)
        ] + (sharedClient.interfaces() ?? [])

        for iface in rawInterfaces.compactMap({ $0 }) {
            let oid = ObjectIdentifier(iface)
            if !seenPointers.contains(oid) {
                seenPointers.insert(oid)
                candidateInterfaces.append(iface)
            }
        }

        // Source 1: CoreWLAN Direct API
        for iface in candidateInterfaces {
            if let valid = cleanedSSID(iface.ssid()) {
                return valid
            }
        }

        // Source 2: CoreWLAN lastNetworkJoined, cachedScanResults() BSSID match, and Tether Device
        for iface in candidateInterfaces {
            let selLast = Selector(("lastNetworkJoined"))
            if iface.responds(to: selLast),
               let net = iface.perform(selLast)?.takeUnretainedValue() as? CWNetwork,
               let valid = cleanedSSID(net.ssid) {
                return valid
            }

            if let currentBSSID = iface.bssid()?.lowercased(),
               let cached = iface.cachedScanResults() {
                for network in cached {
                    if let netBSSID = network.bssid?.lowercased(),
                       netBSSID == currentBSSID,
                       let valid = cleanedSSID(network.ssid) {
                        return valid
                    }
                }
            }

            for tetherSelectorName in ["lastTetherDeviceJoined", "tetherDevice"] {
                let sel = Selector((tetherSelectorName))
                if iface.responds(to: sel),
                   let obj = iface.perform(sel)?.takeUnretainedValue() as? NSObject,
                   obj.responds(to: Selector(("deviceName"))),
                   let deviceName = obj.value(forKey: "deviceName") as? String,
                   let valid = cleanedSSID(deviceName) {
                    return valid
                }
            }
        }

        // Source 3: SCDynamicStore Live AirPort State
        if let storeSSID = fetchSCDynamicStoreSSID(interface: ifaceName) {
            return storeSSID
        }

        guard allowSubprocessFallback else {
            return ""
        }

        // Do not fork subprocesses if Wi-Fi radio is powered off or unassociated
        if let primaryIface = sharedClient.interface(withName: ifaceName) ?? sharedClient.interface() {
            if !primaryIface.powerOn() || (primaryIface.wlanChannel() == nil && primaryIface.rssiValue() == 0) {
                return ""
            }
        }

        let now = Date()
        subprocessFallbackLock.lock()
        let withinCooldown = !forceSubprocess && now.timeIntervalSince(lastSubprocessQueryDate) < subprocessCooldown
        let cachedSubprocessSSID = lastSubprocessCachedSSID
        subprocessFallbackLock.unlock()
        if withinCooldown {
            return cachedSubprocessSSID ?? ""
        }

        // Source 4 & 5: ipconfig getsummary / networksetup (throttled via cooldown)
        let resolvedFromSubprocess = fetchIpconfigSummarySSID(interface: ifaceName)
            ?? fetchAirportNetworkSSID(interface: ifaceName)

        subprocessFallbackLock.lock()
        lastSubprocessQueryDate = Date()
        lastSubprocessCachedSSID = resolvedFromSubprocess
        subprocessFallbackLock.unlock()

        return resolvedFromSubprocess ?? ""
    }

    private static func fetchSCDynamicStoreSSID(interface: String) -> String? {
        let key = "State:/Network/Interface/\(interface)/AirPort" as CFString
        guard let dict = SCDynamicStoreCopyValue(nil, key) as? [String: Any] else {
            return nil
        }

        if let valid = cleanedSSID(dict["SSID_STR"] as? String) {
            return valid
        }

        if let data = dict["SSID"] as? Data,
           let decoded = String(data: data, encoding: .utf8),
           let valid = cleanedSSID(decoded) {
            return valid
        }

        return nil
    }

    private static func fetchIpconfigSummarySSID(interface: String) -> String? {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/ipconfig")
        process.arguments = ["getsummary", interface]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if let output = String(data: data, encoding: .utf8) {
                for line in output.components(separatedBy: .newlines) {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.hasPrefix("BSSID"),
                          let colonIdx = trimmed.firstIndex(of: ":") else { continue }
                    let key = trimmed[..<colonIdx].trimmingCharacters(in: .whitespaces)
                    if key == "SSID" {
                        let rawValue = String(trimmed[trimmed.index(after: colonIdx)...])
                        if let valid = cleanedSSID(rawValue) {
                            return valid
                        }
                    }
                }
            }
        } catch { }
        return nil
    }

    private static func fetchAirportNetworkSSID(interface: String) -> String? {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        process.arguments = ["-getairportnetwork", interface]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if let output = String(data: data, encoding: .utf8) {
                let prefix = "Current Wi-Fi Network:"
                if let range = output.range(of: prefix) {
                    let rawName = String(output[range.upperBound...])
                    if let valid = cleanedSSID(rawName) {
                        return valid
                    }
                }
            }
        } catch { }
        return nil
    }

    // MARK: - On-Demand Refresh & Resilient Retries

    func refreshSSIDIfNeeded(emitEventIfChanged: Bool = false) {
        queue.async { [weak self] in
            guard let self else { return }
            self.pendingEmitEvent = self.pendingEmitEvent || emitEventIfChanged
            self.pendingSSIDRefreshWorkItem?.cancel()

            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let shouldEmit = self.pendingEmitEvent
                self.pendingEmitEvent = false
                self.pendingSSIDRefreshWorkItem = nil

                let resolved = self.resolveCurrentSSID(
                    allowSubprocessFallback: true,
                    forceSubprocess: shouldEmit
                )
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    if !resolved.isEmpty {
                        let changed = (self.wifiSSID != resolved)
                        if changed {
                            self.wifiSSID = resolved
                            Task { @MainActor in
                                HotspotManager.shared.refreshHotspotState()
                            }
                            if shouldEmit && self.isConnectedToWifi {
                                self.event = .wifiConnected(resolved)
                            }
                        }
                    } else if self.isConnectedToWifi && self.wifiSSID.isEmpty {
                        self.scheduleSSIDResolutionRetries()
                    }
                }
            }
            self.pendingSSIDRefreshWorkItem = workItem
            self.queue.asyncAfter(deadline: .now() + 0.15, execute: workItem)
        }
    }

    private func scheduleSSIDResolutionRetries(attemptIndex: Int = 0) {
        let retryDelays: [TimeInterval] = [0.15, 0.4, 0.8, 1.5, 3.0, 5.0]
        guard attemptIndex < retryDelays.count else { return }

        if attemptIndex == 0 {
            ssidRetryWorkItem?.cancel()
        }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let allowSubprocess = (attemptIndex == 0 || attemptIndex == 3)
            let resolved = self.resolveCurrentSSID(
                allowSubprocessFallback: allowSubprocess,
                forceSubprocess: allowSubprocess
            )
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isConnectedToWifi else { return }
                if !resolved.isEmpty {
                    if self.wifiSSID != resolved {
                        self.wifiSSID = resolved
                        Task { @MainActor in
                            HotspotManager.shared.refreshHotspotState()
                        }
                        self.event = .wifiConnected(resolved)
                    }
                } else if self.wifiSSID.isEmpty {
                    self.scheduleSSIDResolutionRetries(attemptIndex: attemptIndex + 1)
                }
            }
        }
        ssidRetryWorkItem = workItem
        queue.asyncAfter(deadline: .now() + retryDelays[attemptIndex], execute: workItem)
    }

    // MARK: - Monitoring

    private func reconcileMonitorPath() {
        guard let existingMonitor = monitor else { return }
        queue.async { [weak self] in
            guard let self else { return }
            self.handlePathUpdate(existingMonitor.currentPath)
        }
    }

    private func scheduleDebouncedNoInternet() {
        noInternetDebounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self,
                  self.isLifecycleStarted,
                  !self.isLifecyclePaused,
                  !self.hasInternetConnection else { return }
            self.event = .noInternet
        }
        noInternetDebounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func startMonitoring() {
        guard monitor == nil else { return }
        let newMonitor = NWPathMonitor()
        newMonitor.pathUpdateHandler = { [weak self] path in
            self?.handlePathUpdate(path)
        }
        newMonitor.start(queue: queue)
        monitor = newMonitor
    }

    private func handlePathUpdate(_ path: NWPath) {
        guard isLifecycleStarted && !isLifecyclePaused else { return }

        let internetNow = (path.status == .satisfied)
        let wifiNow = path.usesInterfaceType(.wifi) && internetNow
        let ssid    = wifiNow ? resolveCurrentSSID(allowSubprocessFallback: true, forceSubprocess: false) : ""

        // Multi-source VPN detection: NWPath interface check + kernel getifaddrs interface query
        let pathVPN = (path.usesInterfaceType(.other) && internetNow)
        let (kernelVPN, resolvedName) = resolveActiveKernelVPN()
        let vpnNow = pathVPN || kernelVPN

        DispatchQueue.main.async {
            if internetNow {
                self.noInternetDebounceWorkItem?.cancel()
                self.noInternetDebounceWorkItem = nil
            }

            if !self.hasSeededInitialState {
                self.hasSeededInitialState = true
                self.hasInternetConnection = internetNow
                self.wasInternetConnected  = internetNow
                self.isConnectedToWifi     = wifiNow
                self.wifiSSID              = ssid
                self.isVPNActive           = vpnNow
                if vpnNow {
                    self.vpnConnectedDate = Date()
                    self.vpnTunnelName    = resolvedName
                }
                if wifiNow && ssid.isEmpty {
                    self.scheduleSSIDResolutionRetries()
                }
                Task { @MainActor in
                    HotspotManager.shared.refreshHotspotState()
                }
                return
            }

            let internetLost     = self.wasInternetConnected && !internetNow
            let internetRestored = !self.wasInternetConnected && internetNow
            let wifiChanged      = (wifiNow != self.isConnectedToWifi)
            let vpnChanged       = (vpnNow != self.isVPNActive)
            let previousSSID     = self.wifiSSID

            if wifiChanged {
                Task { @MainActor in
                    HotspotManager.shared.refreshHotspotState()
                }
            }

            if self.hasInternetConnection != internetNow {
                self.hasInternetConnection = internetNow
            }
            self.wasInternetConnected = internetNow
            if self.isConnectedToWifi != wifiNow {
                self.isConnectedToWifi = wifiNow
            }

            if wifiNow {
                if !ssid.isEmpty && self.wifiSSID != ssid {
                    self.wifiSSID = ssid
                }
            } else {
                self.ssidRetryWorkItem?.cancel()
                self.ssidRetryWorkItem = nil
                if !self.wifiSSID.isEmpty {
                    self.wifiSSID = ""
                }
            }

            if self.isVPNActive != vpnNow {
                self.isVPNActive = vpnNow
            }

            if internetLost {
                self.scheduleDebouncedNoInternet()
            } else if internetRestored {
                if wifiNow {
                    let resolvedForEvent = !ssid.isEmpty ? ssid : self.wifiSSID
                    self.event = .wifiConnected(resolvedForEvent)
                    if resolvedForEvent.isEmpty {
                        self.scheduleSSIDResolutionRetries()
                    }
                } else if vpnNow {
                    let connectDate = self.vpnConnectedDate ?? Date()
                    self.vpnConnectedDate = connectDate
                    self.vpnTunnelName    = resolvedName
                    self.event = .vpnConnected(tunnelName: resolvedName, connectedDate: connectDate)
                } else {
                    self.event = .internetRestored
                }
            } else if vpnChanged {
                if vpnNow {
                    let connectDate = self.vpnConnectedDate ?? Date()
                    self.vpnConnectedDate = connectDate
                    self.vpnTunnelName    = resolvedName
                    self.event = .vpnConnected(tunnelName: resolvedName, connectedDate: connectDate)
                } else {
                    self.vpnConnectedDate = nil
                    self.vpnTunnelName    = ""
                }
            } else if wifiChanged {
                if wifiNow {
                    let resolvedForEvent = !ssid.isEmpty ? ssid : self.wifiSSID
                    self.event = .wifiConnected(resolvedForEvent)
                    if resolvedForEvent.isEmpty {
                        self.scheduleSSIDResolutionRetries()
                    }
                } else {
                    self.event = .wifiDisconnected
                }
            } else if wifiNow {
                if !ssid.isEmpty && ssid != previousSSID {
                    self.event = .wifiConnected(ssid)
                } else if ssid.isEmpty && self.wifiSSID.isEmpty {
                    self.scheduleSSIDResolutionRetries()
                }
            }
        }
    }

    /// Scans active kernel network interfaces via `getifaddrs` for point-to-point tunnels
    /// (`utun`, `ipsec`, `ppp`) established by WireGuard, Tailscale, Cloudflare WARP, or macOS VPNs.
    private func resolveActiveKernelVPN() -> (isActive: Bool, tunnelName: String) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0 else {
            return (false, "VPN Tüneli")
        }
        defer { freeifaddrs(ifaddr) }

        var current = ifaddr
        while current != nil {
            guard let ifa = current?.pointee else { break }
            let flags = Int32(ifa.ifa_flags)
            let isUpAndRunning = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0
            let name = String(cString: ifa.ifa_name)

            if isUpAndRunning && (name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp")) {
                let friendly = humanReadableTunnelName(for: name)
                return (true, friendly)
            }
            current = ifa.ifa_next
        }

        return (false, "VPN Tüneli")
    }

    private func humanReadableTunnelName(for interfaceName: String) -> String {
        if interfaceName.hasPrefix("utun") {
            return "WireGuard / UTUN"
        } else if interfaceName.hasPrefix("ipsec") {
            return "IPSec / IKEv2"
        } else if interfaceName.hasPrefix("ppp") {
            return "L2TP / PPP"
        }
        return "Güvenli VPN"
    }

    // MARK: - Simulation Helper

    func setSimulatedVPN(tunnelName: String, connectedDate: Date) {
        self.isVPNActive      = true
        self.vpnTunnelName    = tunnelName
        self.vpnConnectedDate = connectedDate
        self.event            = .vpnConnected(tunnelName: tunnelName, connectedDate: connectedDate)
    }

    func simulateNoInternet() {
        self.hasInternetConnection = false
        self.event                 = .noInternet
    }
}
