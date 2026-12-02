// NotchPresentationSpec.swift
// DynamicNotch / UI / Components
//
// Single-pass presentation geometry, padding, alignment, corner-radius,
// and rim stroke specification for NotchContainerView.

import SwiftUI

@MainActor
struct ContentPresentationSpec {
    let topEarRadius: CGFloat
    let bottomCornerRadius: CGFloat
    let capsuleCornerRadius: CGFloat
    let expandedTopPadding: CGFloat
    let expandedBottomPadding: CGFloat
    let expandedHorizontalPadding: CGFloat
    let expandedContentAlignment: Alignment
    let rimStrokeColor: Color

    static func resolve(
        displayedContent: NotchState.ContentType?,
        displayedCompactActivity: NotchState.ContentType?,
        isExpanded: Bool,
        hasActiveContent: Bool,
        isCompactWingsSwappingOut: Bool,
        isMenuBarDodging: Bool,
        isFloating: Bool,
        topCutoutClearance: CGFloat,
        effectivePillSize: CGSize,
        isAudioRouteExpanded: Bool
    ) -> ContentPresentationSpec {
        let isDisplayingAlert = displayedContent?.isAlert == true

        let topEarRadius: CGFloat = {
            if isMenuBarDodging {
                return 6.0
            }
            if isExpanded {
                switch displayedContent {
                case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                    return 40.0
                case .screenshot:
                    return 38.0
                case .shelf, .quickNote, .quickReminder, .scribble:
                    return 12.0
                case .noInternet, .hotspot, .clipboard, .onboarding, .emptySquareMenu, .welcomeGreeting, .cameraMirror:
                    return 14.0
                case .timer, .timerSetup:
                    return NotchPositionCalculator.expandedTopEarRadius
                default:
                    break
                }
                if displayedContent?.prefersCompactPresentation == true && !isAudioRouteExpanded {
                    return NotchPositionCalculator.compactTopEarRadius
                }
                return isDisplayingAlert ? 12.0 : NotchPositionCalculator.expandedTopEarRadius
            } else if hasActiveContent && !isCompactWingsSwappingOut {
                return NotchPositionCalculator.compactTopEarRadius
            } else {
                return 6.0
            }
        }()

        let bottomCornerRadius: CGFloat = {
            if isMenuBarDodging {
                return 10.0
            }
            if isExpanded {
                switch displayedContent {
                case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                    return 48.0
                case .screenshot:
                    return 44.0
                case .accessibilityPermissionRequired:
                    return 32.0
                case .clipboard:
                    return 32.0
                case .quickReminder, .quickNote, .scribble:
                    return 28.0
                case .noInternet, .hotspot:
                    return 32.0
                case .shelf, .externalDrive, .hotspotLowBattery:
                    return 22.0
                case .externalDriveEjected:
                    return 18.0
                case .timer, .timerSetup:
                    return 24.0
                case .onboarding, .calendarEvent:
                    return 30.0
                case .emptySquareMenu:
                    return QuickActionMenuGeometryEngine.outerBottomCornerRadius
                case .cameraMirror:
                    return 36.0
                case .welcomeGreeting:
                    return 24.0
                case .volumeChange, .muted:
                    return isAudioRouteExpanded ? 24.0 : 18.0
                case .brightnessChange, .screenRecording:
                    return 16.0
                case .download:
                    return 19.0
                case .nowPlaying:
                    return 32.0
                case .some(let content) where content.isAlert:
                    return 17.0
                default:
                    return 21.0
                }
            } else if hasActiveContent && !isCompactWingsSwappingOut {
                return 12.0
            } else {
                return 10.0
            }
        }()

        let capsuleCornerRadius: CGFloat = {
            if isFloating {
                if !isExpanded {
                    return effectivePillSize.height / 2.0
                }
                if case .welcomeGreeting = displayedContent {
                    return min(effectivePillSize.height / 2.0, 36.0)
                }
                if case .emptySquareMenu = displayedContent {
                    return QuickActionMenuGeometryEngine.outerBottomCornerRadius
                }
                if case .cameraMirror = displayedContent {
                    return 36.0
                }
                return bottomCornerRadius
            }
            return bottomCornerRadius
        }()

        let expandedTopPadding: CGFloat = {
            if isFloating {
                switch displayedContent {
                case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                    return 16.0
                case .screenshot:
                    return 16.0
                case .cameraMirror:
                    return 20.0
                case .nowPlaying:
                    return 16.0
                case .clipboard, .accessibilityPermissionRequired, .spotifyAuthorized:
                    return 16.0
                case .scribble, .externalDrive:
                    return 15.0
                case .noInternet, .hotspot, .quickNote, .quickReminder, .timer, .timerSetup, .shelf, .calendarEvent:
                    return 14.0
                case .volumeChange, .muted:
                    return isAudioRouteExpanded ? 15.0 : 12.0
                case .onboarding:
                    return 18.0
                case .welcomeGreeting:
                    return 26.0
                case .emptySquareMenu:
                    return 0.0
                default:
                    return isDisplayingAlert ? 12.0 : 14.0
                }
            }

            switch displayedContent {
            case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                return topCutoutClearance + 6.0
            case .screenshot:
                return topCutoutClearance + 12.0
            case .clipboard:
                return topCutoutClearance + 10.0
            case .shelf, .externalDrive, .externalDriveEjected, .quickNote, .quickReminder, .hotspotLowBattery:
                return topCutoutClearance + 7.0
            case .scribble:
                return topCutoutClearance + 6.0
            case .timer, .timerSetup:
                return topCutoutClearance + 9.0
            case .volumeChange, .muted:
                return topCutoutClearance + 7.0
            case .onboarding:
                return topCutoutClearance + 12.0
            case .welcomeGreeting:
                return topCutoutClearance + 34.0
            case .spotifyAuthorized:
                return topCutoutClearance + 24.0
            case .accessibilityPermissionRequired:
                return topCutoutClearance + 12.0
            case .emptySquareMenu:
                return 0.0
            case .cameraMirror:
                return topCutoutClearance + 12.0
            case .noInternet, .hotspot, .calendarEvent:
                return topCutoutClearance + 10.0
            default:
                return topCutoutClearance + (isDisplayingAlert ? 5.0 : 7.0)
            }
        }()

        let expandedBottomPadding: CGFloat = {
            if isFloating {
                switch displayedContent {
                case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                    return 16.0
                case .screenshot:
                    return 16.0
                case .cameraMirror:
                    return 20.0
                case .nowPlaying:
                    return 16.0
                case .clipboard, .accessibilityPermissionRequired, .spotifyAuthorized:
                    return 16.0
                case .scribble, .externalDrive:
                    return 15.0
                case .noInternet, .hotspot, .quickNote, .quickReminder, .timer, .timerSetup, .shelf, .calendarEvent:
                    return 14.0
                case .volumeChange, .muted:
                    return isAudioRouteExpanded ? 15.0 : 12.0
                case .onboarding:
                    return 18.0
                case .welcomeGreeting:
                    return 26.0
                case .emptySquareMenu:
                    return 0.0
                default:
                    return isDisplayingAlert ? 12.0 : 14.0
                }
            }

            switch displayedContent {
            case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                return 16.0
            case .screenshot:
                return 32.0
            case .quickNote, .quickReminder:
                return 13.0
            case .quickNoteSaved, .quickReminderSaved, .shortcutRunning, .shortcutCompleted:
                return 12.0
            case .spotifyAuthorized:
                return 24.0
            case .accessibilityPermissionRequired:
                return 16.0
            case .clipboard, .shelf, .externalDrive, .externalDriveEjected, .hotspotLowBattery:
                return 16.0
            case .scribble:
                return 15.0
            case .timer:
                return 0.0
            case .emptySquareMenu:
                return 0.0
            case .cameraMirror:
                return 20.0
            case .timerSetup:
                return 9.0
            case .volumeChange, .muted:
                return 15.0
            case .onboarding:
                return 20.0
            case .welcomeGreeting:
                return 34.0
            case .nowPlaying:
                return 12.0
            case .noInternet, .hotspot, .calendarEvent:
                return 14.0
            default:
                return isDisplayingAlert ? 8.0 : 11.0
            }
        }()

        let expandedHorizontalPadding: CGFloat = {
            if isFloating {
                switch displayedContent {
                case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                    return 20.0
                case .screenshot:
                    return 12.0
                case .cameraMirror, .onboarding:
                    return 20.0
                case .clipboard, .nowPlaying, .timer, .timerSetup, .accessibilityPermissionRequired, .spotifyAuthorized:
                    return 16.0
                case .scribble, .externalDrive:
                    return 15.0
                case .volumeChange, .muted:
                    return isAudioRouteExpanded ? 15.0 : 14.0
                case .noInternet, .hotspot, .quickNote, .quickReminder, .calendarEvent:
                    return 14.0
                case .shelf:
                    return 12.0
                case .welcomeGreeting:
                    return 45.0
                case .emptySquareMenu:
                    return 0.0
                default:
                    return 14.0
                }
            }

            switch displayedContent {
            case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                return 36.0
            case .screenshot:
                return 60.0
            case .clipboard:
                // Floating uses 16pt margin on all sides; notched uses 14pt ear + 16pt inner margin = 30pt.
                // Concentric corner math: 32pt outer corner - 16pt inset = 16pt inner corner radius.
                return isFloating ? 16.0 : 30.0
            case .noInternet:
                // 14.0 (top ear radius / straight wall offset) + 14.0 (margin) = 28.0pt.
                // Exactly matches the 14.0pt bottom margin and concentric button radius (24 - 14 = 10pt).
                return topEarRadius + 14.0
            case .scribble:
                // Straight wall offset (topEarRadius) + 15pt margin = perfect 15pt equidistant border.
                return isFloating ? 15.0 : (topEarRadius + 15.0)
            case .accessibilityPermissionRequired:
                return 22.0
            case .shelf, .externalDrive, .quickNote, .quickReminder, .spotifyAuthorized:
                return 24.0
            case .timer, .timerSetup:
                return 26.0
            case .onboarding:
                return 32.0
            case .welcomeGreeting:
                return isFloating ? 45.0 : max((effectivePillSize.width - 230.0) / 2.0, 65.0)
            case .emptySquareMenu:
                return isFloating ? 0.0 : topEarRadius
            case .cameraMirror:
                return isFloating ? 20.0 : (topEarRadius + 20.0)
            case .hotspot, .calendarEvent:
                return isFloating ? 14.0 : (topEarRadius + 14.0)
            default:
                if displayedContent?.prefersCompactPresentation == true && !isAudioRouteExpanded {
                    return NotchPositionCalculator.compactTopEarRadius + 14.0
                } else if isDisplayingAlert {
                    return 26.0
                } else {
                    return NotchPositionCalculator.expandedTopEarRadius + 14.0
                }
            }
        }()

        let expandedContentAlignment: Alignment = {
            if isFloating {
                switch displayedContent {
                case .emptySquareMenu, .clipboard, .onboarding, .nowPlaying, .calendarEvent, .noInternet, .hotspot:
                    return .top
                default:
                    return .center
                }
            }

            switch displayedContent {
            case .welcomeGreeting:
                return isFloating ? .center : .top
            case .bluetoothConnected(let name) where AirPodsModel(deviceName: name).supportsFullAnimation:
                return .top
            case .screenshot:
                return .top
            case .clipboard, .noInternet, .timer, .timerSetup, .shelf, .hotspot, .onboarding, .quickNote, .quickReminder, .accessibilityPermissionRequired, .spotifyAuthorized, .cameraMirror, .scribble, .calendarEvent:
                return .top
            case .nowPlaying:
                return .top
            case .emptySquareMenu:
                return .top
            default:
                return .center
            }
        }()

        let rimStrokeColor: Color = {
            if isExpanded {
                if case .batteryLow = displayedContent {
                    return Color.notchRed.opacity(0.35)
                }
                if case .timer = displayedContent {
                    return Color(red: 0.975, green: 0.565, blue: 0.187).opacity(0.55)
                }
                if case .noInternet = displayedContent {
                    return Color(red: 0.98, green: 0.62, blue: 0.16).opacity(0.32)
                }
                if case .hotspot(let item) = displayedContent {
                    if item.isLowBattery {
                        return item.batteryColor.opacity(0.34)
                    }
                    return item.isConnected ? Color.notchGreen.opacity(0.28) : Color.white.opacity(0.14)
                }
                if case .hotspotLowBattery(let item) = displayedContent {
                    return item.batteryColor.opacity(0.36)
                }
                return Color.white.opacity(0.14)
            } else if hasActiveContent && !isCompactWingsSwappingOut {
                if case .timer = displayedCompactActivity {
                    return Color(red: 0.975, green: 0.565, blue: 0.187).opacity(0.28)
                }
                if case .noInternet = displayedCompactActivity {
                    return Color(red: 0.98, green: 0.62, blue: 0.16).opacity(0.26)
                }
                return Color.white.opacity(0.08)
            } else {
                return Color.clear
            }
        }()

        return ContentPresentationSpec(
            topEarRadius: topEarRadius,
            bottomCornerRadius: bottomCornerRadius,
            capsuleCornerRadius: capsuleCornerRadius,
            expandedTopPadding: expandedTopPadding,
            expandedBottomPadding: expandedBottomPadding,
            expandedHorizontalPadding: expandedHorizontalPadding,
            expandedContentAlignment: expandedContentAlignment,
            rimStrokeColor: rimStrokeColor
        )
    }
}
