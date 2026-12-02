// ScreenHelper.swift
// DynamicNotch / Utilities
//
// Dynamic multi-display management engine:
// Automatically tracks the active working screen (MacBook built-in vs external displays)
// and coordinates seamless, animated hand-off transitions.

import AppKit

@MainActor
final class ScreenHelper {

    /// Currently active screen hosting the DynamicNotch window.
    private(set) static var targetScreen: NSScreen = initialScreen()

    /// Cached frame of `targetScreen`, refreshed whenever `targetScreen` or screen parameters change.
    private(set) static var cachedTargetFrame: NSRect = targetScreen.frame

    /// Cached localized display subtitle ("Dahili Ekran" for built-in displays).
    private(set) static var cachedDisplayName: String = resolvedDisplayName(for: targetScreen)

    /// Cached `(screen, frame)` pairs avoiding repeated `NSScreen.screens` IPC on mouse moves.
    private static var cachedScreenEntries: [(screen: NSScreen, frame: NSRect)] = NSScreen.screens.map { ($0, $0.frame) }

    private static var isObservingScreenParams: Bool = false

    static func ensureScreenObserverRegistered() {
        guard !isObservingScreenParams else { return }
        isObservingScreenParams = true
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                refreshTargetScreen()
            }
        }
    }

    /// Standard menu bar height on the active target screen.
    static var menuBarHeight: CGFloat {
        let screen = targetScreen
        if screen.safeAreaInsets.top > 0 {
            return screen.safeAreaInsets.top
        }
        let visibleTop = screen.visibleFrame.maxY
        let fullTop = screen.frame.maxY
        let diff = fullTop - visibleTop
        return diff > 0 ? diff : 24.0
    }

    /// Determines the initial screen at launch (prefers screen with physical notch if present).
    private static func initialScreen() -> NSScreen {
        if let notchedScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notchedScreen
        }
        return NSScreen.main ?? NSScreen.screens.first ?? NSScreen()
    }

    /// Returns the screen containing the given point (e.g. mouse cursor location in global screen coordinates).
    static func screen(containing point: NSPoint) -> NSScreen? {
        if NSPointInRect(point, cachedTargetFrame) {
            return targetScreen
        }
        if let match = cachedScreenEntries.first(where: { NSPointInRect(point, $0.frame) }) {
            return match.screen
        }
        let screens = NSScreen.screens
        cachedScreenEntries = screens.map { ($0, $0.frame) }
        return screens.first { NSPointInRect(point, $0.frame) }
    }

    /// Whether the given screen has a physical hardware camera notch.
    static func hasPhysicalNotch(screen: NSScreen) -> Bool {
        screen.safeAreaInsets.top > 0
    }

    private static func resolvedDisplayName(for screen: NSScreen) -> String {
        let raw = screen.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty || raw.lowercased().contains("built-in") {
            return "Dahili Ekran"
        }
        return raw
    }

    /// Updates the active target screen and notifies observers if changed.
    @discardableResult
    static func updateTargetScreen(_ newScreen: NSScreen) -> Bool {
        let newFrame = newScreen.frame
        guard newScreen != targetScreen else {
            cachedTargetFrame = newFrame
            return false
        }
        targetScreen = newScreen
        cachedTargetFrame = newFrame
        cachedDisplayName = resolvedDisplayName(for: newScreen)
        if !cachedScreenEntries.contains(where: { $0.screen == newScreen }) {
            cachedScreenEntries = NSScreen.screens.map { ($0, $0.frame) }
        }
        NotificationCenter.default.post(
            name: .notchTargetScreenDidChange,
            object: newScreen
        )
        return true
    }

    /// Re-evaluates target screen when screen topology or parameters change (e.g. external display disconnected).
    static func refreshTargetScreen() {
        let screens = NSScreen.screens
        cachedScreenEntries = screens.map { ($0, $0.frame) }
        if !screens.contains(targetScreen) {
            targetScreen = initialScreen()
            cachedTargetFrame = targetScreen.frame
            cachedDisplayName = resolvedDisplayName(for: targetScreen)
            NotificationCenter.default.post(
                name: .notchTargetScreenDidChange,
                object: targetScreen
            )
        } else {
            cachedTargetFrame = targetScreen.frame
            cachedDisplayName = resolvedDisplayName(for: targetScreen)
        }
    }
}

extension Notification.Name {
    static let notchTargetScreenDidChange = Notification.Name("notchTargetScreenDidChange")
}
