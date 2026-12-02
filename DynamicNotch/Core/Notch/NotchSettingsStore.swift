// NotchSettingsStore.swift
// DynamicNotch / Core / Notch
//
// In-memory cached UserDefaults preferences and animation curve selection for NotchViewModel.

import SwiftUI

@MainActor
final class NotchSettingsStore {
    private(set) var isNotchEnabled: Bool = true
    private(set) var showNowPlaying: Bool = true
    private(set) var showBattery: Bool = true
    private(set) var showBluetooth: Bool = true
    private(set) var showVolume: Bool = true
    private(set) var showBrightness: Bool = true
    private(set) var showDownloads: Bool = true
    private(set) var showTimer: Bool = true
    private(set) var showClipboard: Bool = true
    private(set) var showScreenshots: Bool = true
    private(set) var showKeyboardBrightness: Bool = true
    private(set) var showExternalDrives: Bool = true
    private(set) var showCalendarEvents: Bool = true
    private(set) var showHotspotBattery: Bool = true
    private(set) var widthMultiplier: CGFloat = 1.0
    private(set) var cachedAnimationStyle: String = "spring"

    var expandAnimation: Animation {
        switch cachedAnimationStyle {
        case "ease": return .easeInOut(duration: 0.34)
        case "fast": return .spring(response: 0.32, dampingFraction: 0.68)
        default:     return SpringConfig.expand
        }
    }

    var collapseAnimation: Animation {
        switch cachedAnimationStyle {
        case "ease": return .easeInOut(duration: 0.34)
        case "fast": return .spring(response: 0.30, dampingFraction: 0.82)
        default:     return SpringConfig.collapse
        }
    }

    @discardableResult
    func reloadFromUserDefaults() -> Bool {
        let prevNotchEnabled = isNotchEnabled
        let prevNowPlaying = showNowPlaying
        let prevBattery = showBattery
        let prevBluetooth = showBluetooth
        let prevVolume = showVolume
        let prevBrightness = showBrightness
        let prevDownloads = showDownloads
        let prevTimer = showTimer
        let prevClipboard = showClipboard
        let prevScreenshots = showScreenshots
        let prevKeyboardBrightness = showKeyboardBrightness
        let prevExternalDrives = showExternalDrives
        let prevCalendarEvents = showCalendarEvents
        let prevHotspotBattery = showHotspotBattery

        let d = UserDefaults.standard
        isNotchEnabled = d.object(forKey: "notchEnabled") as? Bool ?? true
        showNowPlaying = d.object(forKey: "showNowPlaying") as? Bool ?? true
        showBattery = d.object(forKey: "showBattery") as? Bool ?? true
        showBluetooth = d.object(forKey: "showBluetooth") as? Bool ?? true
        showVolume = d.object(forKey: "showVolume") as? Bool ?? true
        showBrightness = d.object(forKey: "showBrightness") as? Bool ?? true
        showDownloads = d.object(forKey: "showDownloads") as? Bool ?? true
        showTimer = d.object(forKey: "showTimer") as? Bool ?? true
        showClipboard = d.object(forKey: "showClipboard") as? Bool ?? true
        showScreenshots = d.object(forKey: "showScreenshots") as? Bool ?? true
        showKeyboardBrightness = d.object(forKey: "showKeyboardBrightness") as? Bool ?? true
        showExternalDrives = d.object(forKey: "showExternalDrives") as? Bool ?? true
        showCalendarEvents = d.object(forKey: "showCalendarEvents") as? Bool ?? true
        showHotspotBattery = d.object(forKey: "showHotspotBattery") as? Bool ?? true
        let mult = d.double(forKey: "notchWidthMultiplier")
        widthMultiplier = mult > 0 ? CGFloat(mult) : 1.0
        cachedAnimationStyle = d.string(forKey: "animationStyle") ?? "spring"

        return prevNotchEnabled != isNotchEnabled
            || prevNowPlaying != showNowPlaying
            || prevBattery != showBattery
            || prevBluetooth != showBluetooth
            || prevVolume != showVolume
            || prevBrightness != showBrightness
            || prevDownloads != showDownloads
            || prevTimer != showTimer
            || prevClipboard != showClipboard
            || prevScreenshots != showScreenshots
            || prevKeyboardBrightness != showKeyboardBrightness
            || prevExternalDrives != showExternalDrives
            || prevCalendarEvents != showCalendarEvents
            || prevHotspotBattery != showHotspotBattery
    }

    func setShowScreenshots(_ newValue: Bool) -> Bool {
        guard newValue != showScreenshots else { return false }
        showScreenshots = newValue
        UserDefaults.standard.set(newValue, forKey: "showScreenshots")
        return true
    }

    func setShowKeyboardBrightness(_ newValue: Bool) -> Bool {
        guard newValue != showKeyboardBrightness else { return false }
        showKeyboardBrightness = newValue
        UserDefaults.standard.set(newValue, forKey: "showKeyboardBrightness")
        return true
    }

    func setShowExternalDrives(_ newValue: Bool) -> Bool {
        guard newValue != showExternalDrives else { return false }
        showExternalDrives = newValue
        UserDefaults.standard.set(newValue, forKey: "showExternalDrives")
        return true
    }

    func setShowCalendarEvents(_ newValue: Bool) -> Bool {
        guard newValue != showCalendarEvents else { return false }
        showCalendarEvents = newValue
        UserDefaults.standard.set(newValue, forKey: "showCalendarEvents")
        return true
    }

    func setShowHotspotBattery(_ newValue: Bool) -> Bool {
        guard newValue != showHotspotBattery else { return false }
        showHotspotBattery = newValue
        UserDefaults.standard.set(newValue, forKey: "showHotspotBattery")
        return true
    }
}
