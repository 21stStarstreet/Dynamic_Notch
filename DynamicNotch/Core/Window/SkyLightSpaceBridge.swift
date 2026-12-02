// SkyLightSpaceBridge.swift
// DynamicNotch / Core / Window
//
// SkyLight Private Spaces & Window Server Bridge

import AppKit
import ApplicationServices

struct DesktopSpace: Identifiable, Equatable {
    let id: UInt64
    let displayUUID: String
    let index: Int
    let globalDesktopIndex: Int?
    let name: String
    let isCurrent: Bool
    let isFullscreenApp: Bool
    let pid: pid_t?
    let appName: String?
}

struct DisplaySpacesGroup: Identifiable, Equatable {
    var id: String { displayUUID }
    let displayUUID: String
    let displayName: String
    let isTargetDisplay: Bool
    let spaces: [DesktopSpace]
}

final class SkyLightSpaceBridge {
    static let shared = SkyLightSpaceBridge()

    private typealias SLSMainConnectionIDType = @convention(c) () -> UInt32
    private typealias SLSSpaceCreateType = @convention(c) (UInt32, Int32, CFDictionary?) -> UInt64
    private typealias SLSSpaceSetAbsoluteLevelType = @convention(c) (UInt32, UInt64, Int32) -> Void
    private typealias SLSAddWindowsToSpacesType = @convention(c) (UInt32, CFArray, CFArray) -> Void
    private typealias SLSShowSpacesType = @convention(c) (UInt32, CFArray) -> Void
    private typealias CGSSetWindowTagsType = @convention(c) (UInt32, UInt32, UnsafePointer<UInt32>, Int32) -> Int32
    private typealias CGSCopyManagedDisplaySpacesType = @convention(c) (UInt32) -> Unmanaged<CFArray>?
    private typealias SLSCopySpacesType = @convention(c) (UInt32, Int32) -> Unmanaged<CFArray>?
    private typealias SLSSpaceCopyNameType = @convention(c) (UInt32, UInt64) -> Unmanaged<CFString>?
    private typealias SLSCopySpacesForWindowsType = @convention(c) (UInt32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias SLSManagedDisplayIsAnimatingType = @convention(c) (UInt32, CFString) -> Bool

    private typealias CGSIsSymbolicHotKeyEnabledFn = @convention(c) (Int32) -> Bool
    private typealias CGSGetSymbolicHotKeyValueFn = @convention(c) (
        Int32,
        UnsafeMutablePointer<UInt16>,
        UnsafeMutablePointer<UInt16>,
        UnsafeMutablePointer<UInt64>
    ) -> Int32

    private var slsMainConnectionID: SLSMainConnectionIDType?
    private var slsSpaceCreate: SLSSpaceCreateType?
    private var slsSpaceSetAbsoluteLevel: SLSSpaceSetAbsoluteLevelType?
    private var slsAddWindowsToSpaces: SLSAddWindowsToSpacesType?
    private var slsShowSpaces: SLSShowSpacesType?
    private var cgsSetWindowTags: CGSSetWindowTagsType?
    private var cgsCopyManagedDisplaySpaces: CGSCopyManagedDisplaySpacesType?
    private var slsCopySpaces: SLSCopySpacesType?
    private var slsSpaceCopyName: SLSSpaceCopyNameType?
    private var slsCopySpacesForWindows: SLSCopySpacesForWindowsType?
    private var slsManagedDisplayIsAnimating: SLSManagedDisplayIsAnimatingType?

    private var cgsIsSymbolicHotKeyEnabled: CGSIsSymbolicHotKeyEnabledFn?
    private var cgsGetSymbolicHotKeyValue: CGSGetSymbolicHotKeyValueFn?

    private let switchQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.spaceSwitch", qos: .userInitiated)
    private let switchLock = NSLock()
    private var switchGeneration: UInt64 = 0

    private var lockSpaceID: UInt64?

    private init() {
        loadSymbols()
    }

    private func loadSymbols() {
        if let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) {
            if let sym = dlsym(handle, "SLSMainConnectionID") {
                slsMainConnectionID = unsafeBitCast(sym, to: SLSMainConnectionIDType.self)
            }
            if let sym = dlsym(handle, "SLSSpaceCreate") {
                slsSpaceCreate = unsafeBitCast(sym, to: SLSSpaceCreateType.self)
            }
            if let sym = dlsym(handle, "SLSSpaceSetAbsoluteLevel") {
                slsSpaceSetAbsoluteLevel = unsafeBitCast(sym, to: SLSSpaceSetAbsoluteLevelType.self)
            }
            if let sym = dlsym(handle, "SLSAddWindowsToSpaces") {
                slsAddWindowsToSpaces = unsafeBitCast(sym, to: SLSAddWindowsToSpacesType.self)
            }
            if let sym = dlsym(handle, "SLSShowSpaces") {
                slsShowSpaces = unsafeBitCast(sym, to: SLSShowSpacesType.self)
            }
            if let sym = dlsym(handle, "CGSSetWindowTags") {
                cgsSetWindowTags = unsafeBitCast(sym, to: CGSSetWindowTagsType.self)
            }
            if let sym = dlsym(handle, "CGSCopyManagedDisplaySpaces") {
                cgsCopyManagedDisplaySpaces = unsafeBitCast(sym, to: CGSCopyManagedDisplaySpacesType.self)
            }
            if let sym = dlsym(handle, "SLSCopySpaces") {
                slsCopySpaces = unsafeBitCast(sym, to: SLSCopySpacesType.self)
            }
            if let sym = dlsym(handle, "SLSSpaceCopyName") {
                slsSpaceCopyName = unsafeBitCast(sym, to: SLSSpaceCopyNameType.self)
            }
            if let sym = dlsym(handle, "SLSCopySpacesForWindows") ?? dlsym(handle, "CGSCopySpacesForWindows") {
                slsCopySpacesForWindows = unsafeBitCast(sym, to: SLSCopySpacesForWindowsType.self)
            }
            if let sym = dlsym(handle, "SLSManagedDisplayIsAnimating") ?? dlsym(handle, "CGSManagedDisplayIsAnimating") {
                slsManagedDisplayIsAnimating = unsafeBitCast(sym, to: SLSManagedDisplayIsAnimatingType.self)
            }
        }

        if let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2) {
            if let sym = dlsym(rtldDefault, "CGSIsSymbolicHotKeyEnabled") {
                cgsIsSymbolicHotKeyEnabled = unsafeBitCast(sym, to: CGSIsSymbolicHotKeyEnabledFn.self)
            }
            if let sym = dlsym(rtldDefault, "CGSGetSymbolicHotKeyValue") {
                cgsGetSymbolicHotKeyValue = unsafeBitCast(sym, to: CGSGetSymbolicHotKeyValueFn.self)
            }
        }
    }

    private func nextSwitchGeneration() -> UInt64 {
        switchLock.lock()
        defer { switchLock.unlock() }
        switchGeneration &+= 1
        return switchGeneration
    }

    private func isCurrentGeneration(_ generation: UInt64) -> Bool {
        switchLock.lock()
        defer { switchLock.unlock() }
        return switchGeneration == generation
    }

    /// Attaches the given window to an unmanaged lock-screen space at level 400
    /// (kSLSSpaceAbsoluteLevelNotificationCenterAtScreenLock) and marks it sticky.
    func attachToLockScreenSpace(windowNumber: Int) {
        guard let getMainConnectionID = slsMainConnectionID,
              let createSpace = slsSpaceCreate,
              let setSpaceLevel = slsSpaceSetAbsoluteLevel,
              let addWindows = slsAddWindowsToSpaces,
              let showSpaces = slsShowSpaces else {
            return
        }

        let cid = getMainConnectionID()
        let wid = UInt32(windowNumber)

        // 1. Mark window sticky across all spaces (tag 0x0800 = CGSTagSticky)
        if let setTags = cgsSetWindowTags {
            var tags: [UInt32] = [0x0800, 0]
            _ = setTags(cid, wid, &tags, 32)
        }

        // 2. Ensure lock space exists and set level to 400 (NotificationCenterAtScreenLock)
        let spaceID: UInt64
        if let existing = lockSpaceID {
            spaceID = existing
        } else {
            spaceID = createSpace(cid, 1, nil)
            lockSpaceID = spaceID
        }
        setSpaceLevel(cid, spaceID, 400)

        // 3. Add window to this lock space and display space
        let winArray = [NSNumber(value: wid)] as CFArray
        let spaceArray = [NSNumber(value: spaceID)] as CFArray
        addWindows(cid, winArray, spaceArray)
        showSpaces(cid, spaceArray)
    }

    /// Detects whether macOS Mission Control / App Exposé / Show Desktop is currently active on screen.
    func isMissionControlActive() -> Bool {
        // Primary: Query active OS spaces (mask 0x9 = kCGSSpaceIncludesCurrent | kCGSSpaceIncludesOS).
        // When Mission Control, App Exposé, or Show Desktop is presented, Dock activates its dedicated
        // OS spaces ("mission-control", "SpacesBarWindowController", "show-front") in mask 0x9.
        if let getMainConnectionID = slsMainConnectionID,
           let copySpaces = slsCopySpaces,
           let copyName = slsSpaceCopyName {
            let cid = getMainConnectionID()
            if let spaceIDs = copySpaces(cid, 0x9)?.takeRetainedValue() as? [NSNumber] {
                for sid in spaceIDs {
                    guard let rawName = copyName(cid, sid.uint64Value)?.takeRetainedValue() as String? else {
                        continue
                    }
                    if rawName == "mission-control"
                        || rawName == "SpacesBarWindowController"
                        || rawName == "show-front"
                        || rawName.contains("mission-control")
                        || rawName.contains("SpacesBar") {
                        return true
                    }
                }
                return false
            }
        }

        // Fallback: Inspect onscreen Dock windows
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for win in windowList {
            guard let owner = win[kCGWindowOwnerName as String] as? String, owner == "Dock" else { continue }
            let layer = win[kCGWindowLayer as String] as? Int ?? -1
            if layer == 0 {
                return true
            }
            if let bounds = win[kCGWindowBounds as String] as? [String: Any],
               let y = bounds["Y"] as? CGFloat, y == -1 {
                return true
            }
            let name = win[kCGWindowName as String] as? String ?? ""
            if name.contains("Mission Control") || name.contains("Expose") || name.contains("Exposé") {
                return true
            }
        }
        return false
    }

    /// Returns the display UUID string corresponding to the given NSScreen.
    func displayUUID(for screen: NSScreen) -> String? {
        guard let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuidRef = CGDisplayCreateUUIDFromDisplayID(screenNumber) else {
            return nil
        }
        return (CFUUIDCreateString(nil, uuidRef.takeRetainedValue()) as String)
    }

    @MainActor
    func displayMetadataSnapshot(for targetScreen: NSScreen) -> (targetUUID: String?, displayNames: [String: String]) {
        let targetUUID = displayUUID(for: targetScreen)
        var names: [String: String] = [:]
        for screen in NSScreen.screens {
            if let uuid = displayUUID(for: screen) {
                names[uuid] = screen.localizedName
            }
        }
        return (targetUUID, names)
    }

    /// Queries all connected displays and their spaces (desktops & fullscreen apps).
    @MainActor
    func fetchAllSpaceGroups(targetScreen: NSScreen) -> [DisplaySpacesGroup] {
        let meta = displayMetadataSnapshot(for: targetScreen)
        return fetchAllSpaceGroups(targetUUID: meta.targetUUID, displayNames: meta.displayNames)
    }

    /// Background-safe query using pre-snapshotted AppKit display metadata.
    func fetchAllSpaceGroups(targetUUID: String?, displayNames: [String: String]) -> [DisplaySpacesGroup] {
        guard let getMainConnectionID = slsMainConnectionID,
              let copySpaces = cgsCopyManagedDisplaySpaces else {
            return []
        }
        let cid = getMainConnectionID()
        guard let rawDisplays = copySpaces(cid)?.takeRetainedValue() as? [[String: Any]] else {
            return []
        }

        var groups: [DisplaySpacesGroup] = []
        var globalDesktopCount = 0

        for (dIdx, dDict) in rawDisplays.enumerated() {
            guard let dUUID = dDict["Display Identifier"] as? String else { continue }
            let currentSpaceID = (dDict["Current Space"] as? [String: Any])?["id64"] as? UInt64 ?? 0
            let rawSpaces = dDict["Spaces"] as? [[String: Any]] ?? []

            let displayName = displayNames[dUUID] ?? "Ekran \(dIdx + 1)"

            var desktopCount = 0
            var spaceList: [DesktopSpace] = []

            for sDict in rawSpaces {
                let sid = sDict["id64"] as? UInt64 ?? 0
                let type = sDict["type"] as? Int ?? 0
                guard sid > 0, (type == 0 || type == 4) else { continue }

                let isCurrent = (sid == currentSpaceID)
                let pid = sDict["pid"] as? pid_t

                var name = ""
                var isFS = false
                var appName: String? = nil
                var globalIndex: Int? = nil

                if type == 0 {
                    desktopCount += 1
                    globalDesktopCount += 1
                    globalIndex = globalDesktopCount
                    name = "Masaüstü \(desktopCount)"
                } else {
                    isFS = true
                    if let pid = pid, let app = NSRunningApplication(processIdentifier: pid) {
                        appName = app.localizedName
                        name = appName ?? "Tam Ekran"
                    } else {
                        name = "Tam Ekran"
                    }
                }

                spaceList.append(
                    DesktopSpace(
                        id: sid,
                        displayUUID: dUUID,
                        index: desktopCount,
                        globalDesktopIndex: globalIndex,
                        name: name,
                        isCurrent: isCurrent,
                        isFullscreenApp: isFS,
                        pid: pid,
                        appName: appName
                    )
                )
            }

            groups.append(
                DisplaySpacesGroup(
                    displayUUID: dUUID,
                    displayName: displayName,
                    isTargetDisplay: (dUUID == targetUUID),
                    spaces: spaceList
                )
            )
        }

        return groups
    }

    func liveSpacesSnapshot(forDisplayUUID displayUUID: String) -> (currentSpaceID: UInt64, orderedSpaceIDs: [UInt64])? {
        guard let getMainConnectionID = slsMainConnectionID,
              let copySpaces = cgsCopyManagedDisplaySpaces else {
            return nil
        }
        let cid = getMainConnectionID()
        guard let rawDisplays = copySpaces(cid)?.takeRetainedValue() as? [[String: Any]] else {
            return nil
        }

        for dDict in rawDisplays {
            let dUUID = dDict["Display Identifier"] as? String ?? ""
            let matches = (dUUID == displayUUID) || (rawDisplays.count == 1 && dUUID == "Main")
            guard matches else { continue }
            let currentID = (dDict["Current Space"] as? [String: Any])?["id64"] as? UInt64 ?? 0
            let rawSpaces = dDict["Spaces"] as? [[String: Any]] ?? []
            var orderedIDs: [UInt64] = []
            orderedIDs.reserveCapacity(rawSpaces.count)

            for sDict in rawSpaces {
                let sid = sDict["id64"] as? UInt64 ?? 0
                let type = sDict["type"] as? Int ?? 0
                if sid > 0 && (type == 0 || type == 4) {
                    orderedIDs.append(sid)
                }
            }
            return (currentID, orderedIDs)
        }
        return nil
    }

    func currentSpaceID(forDisplayUUID displayUUID: String) -> UInt64? {
        liveSpacesSnapshot(forDisplayUUID: displayUUID)?.currentSpaceID
    }

    private func isDisplayAnimating(_ displayUUID: String) -> Bool {
        guard let getMainConnectionID = slsMainConnectionID,
              let isAnimating = slsManagedDisplayIsAnimating else {
            return false
        }
        return isAnimating(getMainConnectionID(), displayUUID as CFString)
    }

    private func waitForDisplayAnimationToSettle(displayUUID: String, timeout: TimeInterval, generation: UInt64) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard isCurrentGeneration(generation) else { return }
            if !isDisplayAnimating(displayUUID) {
                return
            }
            usleep(20_000)
        }
    }

    private func postKeyChord(keyCode: CGKeyCode, modifiers: CGEventFlags) -> Bool {
        let source = CGEventSource(stateID: .hidSystemState)
        let modifierKeyMap: [(flag: CGEventFlags, keyCode: CGKeyCode)] = [
            (.maskControl, 59),   // kVK_Control
            (.maskAlternate, 58), // kVK_Option
            (.maskShift, 56),     // kVK_Shift
            (.maskCommand, 55)    // kVK_Command
        ]
        let activeMods = modifierKeyMap.filter { modifiers.contains($0.flag) }
        let modFlags = modifiers.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand])

        for mod in activeMods {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: mod.keyCode, keyDown: true) else {
                return false
            }
            down.flags = modFlags
            down.post(tap: .cghidEventTap)
        }

        if !activeMods.isEmpty {
            usleep(12_000)
        }

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            for mod in activeMods.reversed() {
                if let up = CGEvent(keyboardEventSource: source, virtualKey: mod.keyCode, keyDown: false) {
                    up.flags = []
                    up.post(tap: .cghidEventTap)
                }
            }
            return false
        }

        keyDown.flags = modifiers
        keyDown.post(tap: .cghidEventTap)
        usleep(28_000)

        keyUp.flags = modifiers
        keyUp.post(tap: .cghidEventTap)

        if !activeMods.isEmpty {
            usleep(12_000)
        }

        for mod in activeMods.reversed() {
            if let up = CGEvent(keyboardEventSource: source, virtualKey: mod.keyCode, keyDown: false) {
                up.flags = []
                up.post(tap: .cghidEventTap)
            }
        }
        return true
    }

    private func postEnabledSymbolicHotKey(_ hotKeyID: Int32) -> Bool {
        guard let isEnabled = cgsIsSymbolicHotKeyEnabled,
              let getValue = cgsGetSymbolicHotKeyValue,
              isEnabled(hotKeyID) else {
            return false
        }

        var unichar: UInt16 = 0
        var keyCode: UInt16 = 0
        var modifiers: UInt64 = 0
        guard getValue(hotKeyID, &unichar, &keyCode, &modifiers) == 0,
              keyCode != 0xFFFF else {
            return false
        }

        return postKeyChord(
            keyCode: CGKeyCode(keyCode),
            modifiers: CGEventFlags(rawValue: modifiers)
        )
    }

    private func postAppleScriptSpaceStep(moveRight: Bool) -> Bool {
        let keyCode = moveRight ? 124 : 123
        let source = """
        tell application "System Events"
            key code \(keyCode) using {control down}
        end tell
        """
        return AppleScriptExecutor.execute(source).errorMessage == nil
    }

    private func findExclusiveAppPID(onSpaceID targetSpaceID: UInt64, excludingSpaceID currentSpaceID: UInt64) -> pid_t? {
        guard let getMainConnectionID = slsMainConnectionID,
              let copySpacesForWindows = slsCopySpacesForWindows,
              let windowList = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        let cid = getMainConnectionID()
        let ownPID = ProcessInfo.processInfo.processIdentifier

        var orderedPIDs: [pid_t] = []
        var spacesByPID: [pid_t: Set<UInt64>] = [:]

        for win in windowList {
            let layer = win[kCGWindowLayer as String] as? Int ?? -1
            let pid = win[kCGWindowOwnerPID as String] as? pid_t ?? 0
            let wid = win[kCGWindowNumber as String] as? Int ?? 0
            guard layer == 0, pid > 0, pid != ownPID, wid > 0 else { continue }

            if let bounds = win[kCGWindowBounds as String] as? [String: Any] {
                let w = bounds["Width"] as? CGFloat ?? 0
                let h = bounds["Height"] as? CGFloat ?? 0
                guard w >= 50, h >= 50 else { continue }
            }

            guard let spaceNums = copySpacesForWindows(cid, 0x7, [NSNumber(value: wid)] as CFArray)?.takeRetainedValue() as? [NSNumber] else {
                continue
            }

            if spacesByPID[pid] == nil {
                orderedPIDs.append(pid)
                spacesByPID[pid] = Set<UInt64>()
            }
            for sNum in spaceNums {
                spacesByPID[pid]?.insert(sNum.uint64Value)
            }
        }

        for pid in orderedPIDs {
            guard let pidSpaces = spacesByPID[pid],
                  pidSpaces.contains(targetSpaceID),
                  !pidSpaces.contains(currentSpaceID) else {
                continue
            }
            if let app = NSRunningApplication(processIdentifier: pid),
               app.activationPolicy == .regular,
               !app.isHidden,
               !app.isTerminated {
                return pid
            }
        }

        return nil
    }

    private func activateApplication(pid: pid_t) {
        DispatchQueue.main.async {
            guard let app = NSRunningApplication(processIdentifier: pid) else { return }
            if #available(macOS 14.0, *) {
                NSApp.yieldActivation(to: app)
                app.activate()
            } else {
                app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
            }
        }
    }

    private func interruptibleSleep(_ duration: TimeInterval, generation: UInt64) -> Bool {
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline {
            if !isCurrentGeneration(generation) {
                return false
            }
            usleep(25_000)
        }
        return isCurrentGeneration(generation)
    }

    private func waitForSpaceChange(
        displayUUID: String,
        from previousID: UInt64,
        targetID: UInt64,
        timeout: TimeInterval,
        generation: UInt64
    ) -> UInt64? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard isCurrentGeneration(generation) else { return nil }
            if let current = currentSpaceID(forDisplayUUID: displayUUID) {
                if current == targetID {
                    return current
                }
                if current != previousID {
                    return current
                }
            }
            usleep(25_000)
        }
        return nil
    }

    /// Safely switches to the target space using native macOS mechanisms:
    /// - Tier 1: Fullscreen App activation.
    /// - Tier 2: Direct 1-hop jump for Desktop 1...16 using enabled macOS symbolic hotkeys (118..133).
    /// - Tier 3: Native 1-hop activation of an app whose windows reside exclusively on the target space.
    /// - Tier 4: Closed-loop live-verified step-by-step navigation with automatic transport fallback.
    func switchToSpaceSafely(targetSpace: DesktopSpace, allSpaces: [DesktopSpace]) {
        func logDebug(_ msg: String) {
            #if DEBUG
            NSLog("[DynamicNotch Space] %@", msg)
            #endif
        }

        enum StepTransport: Equatable {
            case liveSymbolicHotKey
            case controlArrowWithFn
            case controlArrowOnly
            case appleScript
        }

        let generation = nextSwitchGeneration()

        struct SwitchScreenSnapshot {
            let targetScreenFrame: CGRect?
            let primaryScreenHeight: CGFloat
            let mouseLocation: CGPoint
        }

        let captureSnapshot: () -> SwitchScreenSnapshot = {
            let targetScreen = NSScreen.screens.first(where: { self.displayUUID(for: $0) == targetSpace.displayUUID })
            let primaryH = NSScreen.screens.first?.frame.height ?? (targetScreen?.frame.height ?? 0)
            return SwitchScreenSnapshot(
                targetScreenFrame: targetScreen?.frame,
                primaryScreenHeight: primaryH,
                mouseLocation: NSEvent.mouseLocation
            )
        }

        let runSwitch: (SwitchScreenSnapshot) -> Void = { [weak self] screenSnapshot in
            guard let self else { return }
            logDebug("switchToSpaceSafely -> Target: '\(targetSpace.name)' id=\(targetSpace.id), globalIdx=\(String(describing: targetSpace.globalDesktopIndex)), isFS=\(targetSpace.isFullscreenApp), display=\(targetSpace.displayUUID)")

            self.switchQueue.async { [weak self] in
                guard let self else { return }
                guard self.isCurrentGeneration(generation) else { return }

                let liveCurrent = self.currentSpaceID(forDisplayUUID: targetSpace.displayUUID) ?? 0
                if liveCurrent == targetSpace.id {
                    logDebug("Already on target space id=\(targetSpace.id)")
                    return
                }

                // Tier 1: Fullscreen App space activation
                if targetSpace.isFullscreenApp, let pid = targetSpace.pid {
                    logDebug("Tier 1: Activating Fullscreen App pid=\(pid)")
                    self.activateApplication(pid: pid)
                    if let observed = self.waitForSpaceChange(
                        displayUUID: targetSpace.displayUUID,
                        from: liveCurrent,
                        targetID: targetSpace.id,
                        timeout: 0.45,
                        generation: generation
                    ), observed == targetSpace.id {
                        logDebug("Tier 1 succeeded")
                        return
                    }
                }

                guard self.isCurrentGeneration(generation) else { return }

                let axTrusted = AXIsProcessTrusted()

                // Tier 2: Direct 1-hop jump for Desktop 1...16 using enabled macOS symbolic hotkeys (118..133)
                if axTrusted,
                   !targetSpace.isFullscreenApp,
                   let globalIdx = targetSpace.globalDesktopIndex,
                   (1...16).contains(globalIdx) {
                    let directHotKeyID = Int32(118 + globalIdx - 1)
                    let startID = self.currentSpaceID(forDisplayUUID: targetSpace.displayUUID) ?? liveCurrent
                    if self.postEnabledSymbolicHotKey(directHotKeyID) {
                        logDebug("Tier 2: Posted enabled symbolic hotkey \(directHotKeyID) for global desktop #\(globalIdx)")
                        if let observed = self.waitForSpaceChange(
                            displayUUID: targetSpace.displayUUID,
                            from: startID,
                            targetID: targetSpace.id,
                            timeout: 0.45,
                            generation: generation
                        ), observed == targetSpace.id {
                            logDebug("Tier 2 direct jump succeeded")
                            return
                        }
                    }
                }

                guard self.isCurrentGeneration(generation) else { return }

                // Tier 3: Native 1-hop activation of an exclusive app window on the target space
                if !targetSpace.isFullscreenApp {
                    let currentID = self.currentSpaceID(forDisplayUUID: targetSpace.displayUUID) ?? liveCurrent
                    if let pid = self.findExclusiveAppPID(onSpaceID: targetSpace.id, excludingSpaceID: currentID) {
                        logDebug("Tier 3: Activating exclusive app pid=\(pid) on space id=\(targetSpace.id)")
                        self.activateApplication(pid: pid)
                        if let observed = self.waitForSpaceChange(
                            displayUUID: targetSpace.displayUUID,
                            from: currentID,
                            targetID: targetSpace.id,
                            timeout: 0.40,
                            generation: generation
                        ), observed == targetSpace.id {
                            logDebug("Tier 3 exclusive app activation succeeded")
                            return
                        }
                    }
                }

                guard self.isCurrentGeneration(generation) else { return }

                if !axTrusted {
                    logDebug("Accessibility permission missing; requesting access while attempting AppleScript fallback")
                    DispatchQueue.main.async {
                        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                        _ = AXIsProcessTrustedWithOptions(options)
                    }
                }

                // Ensure cursor sits on target display when multiple monitors exist (using Quartz top-left coordinates)
                if let frame = screenSnapshot.targetScreenFrame,
                   !frame.contains(screenSnapshot.mouseLocation) {
                    let quartzPoint = CGPoint(
                        x: frame.midX,
                        y: screenSnapshot.primaryScreenHeight - frame.midY
                    )
                    logDebug("Warping cursor to target display Quartz center: \(quartzPoint)")
                    CGWarpMouseCursorPosition(quartzPoint)
                    guard self.interruptibleSleep(0.025, generation: generation) else { return }
                }

                // Tier 4: Closed-loop live-verified step-by-step navigation with automatic transport fallback
                let maxSteps = min(max(allSpaces.count + 2, 6), 18)
                var preferredTransport: StepTransport = axTrusted ? .liveSymbolicHotKey : .appleScript
                let baseOrder: [StepTransport] = axTrusted
                    ? [.liveSymbolicHotKey, .controlArrowWithFn, .controlArrowOnly, .appleScript]
                    : [.appleScript]

                for step in 0..<maxSteps {
                    guard self.isCurrentGeneration(generation) else { return }

                    self.waitForDisplayAnimationToSettle(
                        displayUUID: targetSpace.displayUUID,
                        timeout: 0.55,
                        generation: generation
                    )
                    guard self.isCurrentGeneration(generation) else { return }

                    guard let snapshot = self.liveSpacesSnapshot(forDisplayUUID: targetSpace.displayUUID) else {
                        logDebug("Tier 4 abort: failed to read live spaces snapshot")
                        return
                    }
                    if snapshot.currentSpaceID == targetSpace.id {
                        logDebug("Tier 4 reached target space id=\(targetSpace.id) before step \(step + 1)")
                        return
                    }

                    guard let currentIdx = snapshot.orderedSpaceIDs.firstIndex(of: snapshot.currentSpaceID),
                          let targetIdx = snapshot.orderedSpaceIDs.firstIndex(of: targetSpace.id) else {
                        logDebug("Tier 4 abort: current or target space missing in live list")
                        return
                    }
                    guard currentIdx != targetIdx else { return }

                    let moveRight = targetIdx > currentIdx
                    let stepHotKeyID: Int32 = moveRight ? 81 : 79
                    let arrowKeyCode: CGKeyCode = moveRight ? 124 : 123

                    var candidates: [StepTransport] = []
                    if baseOrder.contains(preferredTransport) {
                        candidates.append(preferredTransport)
                    }
                    for transport in baseOrder where transport != preferredTransport {
                        candidates.append(transport)
                    }

                    var moved = false
                    for transport in candidates {
                        guard self.isCurrentGeneration(generation) else { return }

                        let posted: Bool
                        switch transport {
                        case .liveSymbolicHotKey:
                            posted = self.postEnabledSymbolicHotKey(stepHotKeyID)
                        case .controlArrowWithFn:
                            posted = self.postKeyChord(keyCode: arrowKeyCode, modifiers: [.maskControl, .maskSecondaryFn])
                        case .controlArrowOnly:
                            posted = self.postKeyChord(keyCode: arrowKeyCode, modifiers: .maskControl)
                        case .appleScript:
                            posted = self.postAppleScriptSpaceStep(moveRight: moveRight)
                        }

                        guard posted else { continue }
                        logDebug("Tier 4 step \(step + 1) via \(transport): currentIdx=\(currentIdx) -> targetIdx=\(targetIdx) (\(moveRight ? "right" : "left"))")

                        if let observed = self.waitForSpaceChange(
                            displayUUID: targetSpace.displayUUID,
                            from: snapshot.currentSpaceID,
                            targetID: targetSpace.id,
                            timeout: 0.45,
                            generation: generation
                        ) {
                            preferredTransport = transport
                            moved = true
                            if observed == targetSpace.id {
                                logDebug("Tier 4 reached target space id=\(targetSpace.id) via \(transport)")
                                return
                            }
                            self.waitForDisplayAnimationToSettle(
                                displayUUID: targetSpace.displayUUID,
                                timeout: 0.55,
                                generation: generation
                            )
                            guard self.interruptibleSleep(0.08, generation: generation) else { return }
                            break
                        }
                    }

                    if !moved {
                        logDebug("Tier 4 abort: all step transports failed on step \(step + 1)")
                        return
                    }
                }
            }
        }

        if Thread.isMainThread {
            runSwitch(captureSnapshot())
        } else {
            DispatchQueue.main.async {
                runSwitch(captureSnapshot())
            }
        }
    }
}
