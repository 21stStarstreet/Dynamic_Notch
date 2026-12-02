// AppearanceControlManager.swift
// DynamicNotch / Features / ControlCenter
//
// Appearance (Dark Mode & Night Shift) Manager.

import SwiftUI
import AppKit
import Combine
import ObjectiveC.runtime

@MainActor
final class AppearanceControlManager: ObservableObject {

    static let shared = AppearanceControlManager()

    @Published private(set) var isDarkMode: Bool = false
    @Published private(set) var isNightShiftEnabled: Bool = false
    @Published private(set) var isNightShiftAvailable: Bool = false

    private var blueLightClient: NSObject?
    private var blueLightClass: AnyClass?
    private var isTogglingDarkMode: Bool = false
    private var isLoadingBlueLightFramework: Bool = false
    private var hasAttemptedBlueLightLoad: Bool = false
    private nonisolated(unsafe) var themeObserverToken: NSObjectProtocol?

    private init() {
        refreshDarkModeStatus()

        themeObserverToken = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDarkModeStatus()
            }
        }

        preloadBlueLightClientInBackground()
    }

    deinit {
        if let token = themeObserverToken {
            DistributedNotificationCenter.default().removeObserver(token)
        }
    }

    func refreshState() {
        refreshDarkModeStatus()
        refreshNightShiftStatus()
    }

    func refreshDarkModeStatus() {
        let dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        if isDarkMode != dark {
            isDarkMode = dark
        }
    }

    func toggleDarkMode() {
        guard !isTogglingDarkMode else { return }
        isTogglingDarkMode = true
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        let source = "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
        AppleScriptExecutor.executeAsync(source) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.isTogglingDarkMode = false }
                self.refreshDarkModeStatus()
                try? await Task.sleep(nanoseconds: 160_000_000)
                self.refreshDarkModeStatus()
            }
        }
    }

    func refreshNightShiftStatus() {
        if blueLightClient == nil {
            if !hasAttemptedBlueLightLoad {
                preloadBlueLightClientInBackground()
                return
            }
            setupBlueLightClientIfNeeded()
        }
        guard let client = blueLightClient, let cls = blueLightClass else { return }

        let getSelector = NSSelectorFromString("getBlueLightStatus:")
        guard let method = class_getInstanceMethod(cls, getSelector) else { return }

        typealias GetBlueLightStatusFn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> ObjCBool
        let impl = unsafeBitCast(method_getImplementation(method), to: GetBlueLightStatusFn.self)

        // CoreBrightness CBBlueLightStatus struct C ABI layout (40 bytes):
        // offset 1: BOOL enabled, offset 32: BOOL available. Allocate 64 zeroed bytes for safety.
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: 64, alignment: 8)
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: 64)
        defer { buffer.deallocate() }

        let ok = impl(client, getSelector, buffer).boolValue
        if ok {
            let enabled = buffer.load(fromByteOffset: 1, as: UInt8.self) != 0
            let available = buffer.load(fromByteOffset: 32, as: UInt8.self) != 0
            if isNightShiftEnabled != enabled {
                isNightShiftEnabled = enabled
            }
            if isNightShiftAvailable != available {
                isNightShiftAvailable = available
            }
        }
    }

    func toggleNightShift() {
        setupBlueLightClientIfNeeded()
        guard let client = blueLightClient, let cls = blueLightClass else { return }

        let target = !isNightShiftEnabled
        let setSelector = NSSelectorFromString("setEnabled:")
        guard let method = class_getInstanceMethod(cls, setSelector) else { return }

        typealias SetBlueLightEnabledFn = @convention(c) (AnyObject, Selector, ObjCBool) -> ObjCBool
        let impl = unsafeBitCast(method_getImplementation(method), to: SetBlueLightEnabledFn.self)

        if impl(client, setSelector, ObjCBool(target)).boolValue, isNightShiftEnabled != target {
            isNightShiftEnabled = target
        }
        refreshNightShiftStatus()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    private func preloadBlueLightClientInBackground() {
        guard blueLightClient == nil, !isLoadingBlueLightFramework, !hasAttemptedBlueLightLoad else { return }
        isLoadingBlueLightFramework = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoadingBlueLightFramework = false
                self.hasAttemptedBlueLightLoad = true
                self.initializeBlueLightClientAfterLoad()
                self.refreshNightShiftStatus()
            }
        }
    }

    private func setupBlueLightClientIfNeeded() {
        guard blueLightClient == nil else { return }
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        hasAttemptedBlueLightLoad = true
        initializeBlueLightClientAfterLoad()
    }

    private func initializeBlueLightClientAfterLoad() {
        guard blueLightClient == nil else { return }
        guard let cls = NSClassFromString("CBBlueLightClient") else { return }
        blueLightClass = cls

        let supportsSelector = NSSelectorFromString("supportsBlueLightReduction")
        if let method = class_getClassMethod(cls, supportsSelector) {
            typealias SupportsFn = @convention(c) (AnyClass, Selector) -> ObjCBool
            let impl = unsafeBitCast(method_getImplementation(method), to: SupportsFn.self)
            let supported = impl(cls, supportsSelector).boolValue
            if isNightShiftAvailable != supported {
                isNightShiftAvailable = supported
            }
        }

        if let nsObjType = cls as? NSObject.Type {
            blueLightClient = nsObjType.init()
        }
    }
}
