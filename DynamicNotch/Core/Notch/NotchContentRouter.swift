// NotchContentRouter.swift
// DynamicNotch / Core / Notch
//
// Maps the current NotchState to the corresponding feature SwiftUI View when
// the notch is expanded (either via mouse hover or a transient Alert).

import SwiftUI
import AVFoundation

struct NotchContentRouter: View {

    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        if let content = viewModel.displayedContent {
            routedView(for: content)
        } else if case .expanded(let content) = viewModel.state {
            routedView(for: content)
        }
    }

    @ViewBuilder
    private func routedView(for content: NotchState.ContentType) -> some View {
        switch content {
        case .nowPlaying(let info):
            NowPlayingView(
                info: info,
                observer: viewModel.mediaObserver,
                volumeObserver: viewModel.volumeObserver
            )

        case .download(let primary, let all):
            DownloadProgressView(primary: primary, allDownloads: all)

        case .batteryCharging:
            BatteryAlertView(
                type: .charging,
                percentage: viewModel.batteryObserver.percentage
            )

        case .batteryLow:
            BatteryAlertView(
                type: .low,
                percentage: viewModel.batteryObserver.percentage
            )

        case .batteryFull:
            BatteryAlertView(
                type: .full,
                percentage: 100
            )

        case .bluetoothConnected(let name):
            let model = AirPodsModel(deviceName: name)
            if model.supportsFullAnimation {
                AirPodsNotchAlertView(
                    deviceName: name,
                    model: model,
                    battery: viewModel.bluetoothObserver.airPodsBattery(for: name),
                    singleBattery: viewModel.bluetoothObserver.batteryPercentage(for: name)
                )
            } else {
                BluetoothAlertView(
                    deviceName: name,
                    connected: true,
                    batteryPercentage: viewModel.bluetoothObserver.batteryPercentage(for: name)
                )
            }

        case .bluetoothDisconnected(let name):
            BluetoothAlertView(deviceName: name, connected: false)

        case .focusChanged(let isActive):
            FocusAlertView(isActive: isActive)

        case .muted(let isMuted):
            VolumeHUDView(
                volume: viewModel.volumeObserver.volume,
                isMuted: isMuted,
                deviceName: viewModel.volumeObserver.outputDeviceName,
                onToggleMute: { viewModel.toggleMuteFromHUD() },
                onSetVolume: { viewModel.setVolumeFromHUD($0) }
            )

        case .volumeChange(let vol):
            VolumeHUDView(
                volume: vol,
                isMuted: viewModel.volumeObserver.isMuted,
                deviceName: viewModel.volumeObserver.outputDeviceName,
                onToggleMute: { viewModel.toggleMuteFromHUD() },
                onSetVolume: { viewModel.setVolumeFromHUD($0) }
            )

        case .brightnessChange(let b):
            BrightnessHUDView(
                brightness: b,
                screenName: NSScreen.main?.localizedName ?? "Ekran Parlaklığı",
                onSetBrightness: { viewModel.setBrightnessFromHUD($0) }
            )

        case .keyboardBrightnessChange(let b):
            KeyboardBrightnessHUDView(
                brightness: b,
                onSetBrightness: { viewModel.setKeyboardBrightnessFromHUD($0) }
            )

        case .wifiConnected(let ssid):
            NetworkAlertView(ssid: ssid, connected: true, isVPN: false)

        case .wifiDisconnected:
            NetworkAlertView(ssid: nil, connected: false, isVPN: false)

        case .vpnConnected(let name, let date):
            NetworkAlertView(tunnelName: name, connectedDate: date)

        case .screenRecording(let startDate):
            ScreenRecordingLiveActivityView(
                startDate: startDate,
                onStop: { [weak viewModel] in
                    viewModel?.screenRecordingObserver.stopRecording()
                }
            )

        case .timer(let item):
            TimerLiveActivityView(
                item: item,
                observer: viewModel.timerObserver,
                onCancel: {
                    viewModel.cancelTimer()
                }
            )

        case .noInternet:
            NoInternetAlertView(
                onDismiss: { viewModel.dismissCurrentAlert() },
                onSettings: { viewModel.openNetworkSettings() }
            )

        case .clipboard:
            ClipboardView(
                observer: viewModel.clipboardObserver,
                onDismiss: { viewModel.dismissCurrentAlert() },
                onItemsChanged: { newItems in
                    viewModel.updateClipboardItems(newItems)
                }
            )

        case .quickNote:
            QuickNoteComposerView(
                onSave: { noteText in
                    viewModel.saveQuickNote(text: noteText)
                },
                onDismiss: {
                    viewModel.dismissCurrentAlert()
                },
                onSetKeyFocus: { [weak viewModel] enabled in
                    viewModel?.setKeyFocus(enabled)
                }
            )

        case .quickNoteSaved(let title):
            QuickNoteSavedAlertView(
                title: title,
                onDismiss: {
                    viewModel.dismissCurrentAlert()
                }
            )

        case .quickReminder:
            QuickReminderComposerView(
                onSave: { reminderText, dueOption, isHighPriority in
                    viewModel.saveQuickReminder(text: reminderText, dueOption: dueOption, isHighPriority: isHighPriority)
                },
                onDismiss: {
                    viewModel.dismissCurrentAlert()
                },
                onSetKeyFocus: { [weak viewModel] enabled in
                    viewModel?.setKeyFocus(enabled)
                }
            )

        case .quickReminderSaved(let title):
            QuickReminderSavedAlertView(
                title: title,
                onDismiss: {
                    viewModel.dismissCurrentAlert()
                }
            )

        case .shortcutRunning(let item):
            ShortcutExecutionLiveActivityView(
                item: item,
                onStop: {
                    viewModel.cancelShortcutExecution(id: item.id)
                }
            )

        case .shortcutCompleted(let item):
            ShortcutExecutionAlertView(
                item: item,
                onDismiss: {
                    viewModel.dismissCurrentAlert()
                }
            )

        case .scribble:
            ScribbleCanvasView(
                onCommit: { recognizedText in
                    // Automatically injected via ScribbleTextInjector
                },
                onDismiss: {
                    viewModel.dismissCurrentAlert()
                }
            )

        case .timerSetup:
            TimerSetupView(
                observer: viewModel.timerObserver,
                onDismiss: { viewModel.dismissCurrentAlert() },
                onSetKeyFocus: { [weak viewModel] enabled in
                    viewModel?.setKeyFocus(enabled)
                }
            )

        case .screenshot(let item):
            ScreenshotAlertView(
                item: item,
                observer: viewModel.screenshotObserver,
                notchBottomY: viewModel.pillSize.height,
                onDismiss: { viewModel.dismissCurrentAlert() }
            )

        case .shelf:
            ShelfView(
                onDismiss: { viewModel.dismissShelf() }
            )

        case .externalDrive(let drives):
            ExternalDriveView(drives: drives)

        case .externalDriveEjected(let name, let success):
            ExternalDriveEjectedAlertView(driveName: name, success: success)

        case .calendarEvent(let event):
            CalendarEventView(event: event)

        case .calendarAlert(let event):
            CalendarEventAlertView(
                event: event,
                onDismiss: { viewModel.dismissCurrentAlert() }
            )

        case .hotspot(let hotspot):
            HotspotCardView(hotspot: hotspot)

        case .hotspotLowBattery(let hotspot):
            HotspotAlertView(
                hotspot: hotspot,
                onDismiss: { viewModel.dismissCurrentAlert() }
            )

        case .onboarding(let step):
            OnboardingNotchView(
                step: step,
                onStepChange: { nextStep in
                    NotchOnboardingManager.shared.show(step: nextStep)
                },
                onFinish: {
                    NotchOnboardingManager.shared.finishOnboarding()
                }
            )

        case .accessibilityPermissionRequired:
            AccessibilityPermissionAlertView(
                onGrant: { [weak viewModel] in
                    SpotifyAPIService.shared.startAuthFlow()
                    viewModel?.dismissCurrentAlert()
                },
                onDismiss: { [weak viewModel] in
                    viewModel?.dismissCurrentAlert()
                }
            )

        case .spotifyAuthorized:
            SpotifySuccessCheckmarkView()

        case .emptySquareMenu:
            SquareActionMenuView(viewModel: viewModel)

        case .cameraMirror:
            CameraMirrorView(onDismiss: { [weak viewModel] in
                viewModel?.collapseToIdleOrCompact()
            })

        case .welcomeGreeting:
            WelcomeAnimatedTextView(
                isSingleRound: true,
                onCompletion: {
                    NotchOnboardingManager.shared.finishWelcomeGreeting()
                }
            )
        }
    }
}

// MARK: - Apple Colored App Symbols (Zero Glow, Identical Dimensions 46×46)

struct AppleNotesSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.82, blue: 0.20),
                            Color(red: 0.96, green: 0.65, blue: 0.06)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "note.text")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleRemindersSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.97),
                            Color(white: 0.88)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.40), lineWidth: 0.5)
                )

            VStack(alignment: .leading, spacing: 3.5) {
                HStack(spacing: 3.5) {
                    Circle().fill(Color(red: 0.0, green: 0.48, blue: 1.0)).frame(width: 5, height: 5)
                    Capsule().fill(Color.black.opacity(0.32)).frame(width: 18, height: 2.2)
                }
                HStack(spacing: 3.5) {
                    Circle().fill(Color(red: 1.0, green: 0.23, blue: 0.19)).frame(width: 5, height: 5)
                    Capsule().fill(Color.black.opacity(0.32)).frame(width: 18, height: 2.2)
                }
                HStack(spacing: 3.5) {
                    Circle().fill(Color(red: 1.0, green: 0.58, blue: 0.0)).frame(width: 5, height: 5)
                    Capsule().fill(Color.black.opacity(0.32)).frame(width: 18, height: 2.2)
                }
                HStack(spacing: 3.5) {
                    Circle().fill(Color(red: 0.20, green: 0.78, blue: 0.35)).frame(width: 5, height: 5)
                    Capsule().fill(Color.black.opacity(0.32)).frame(width: 18, height: 2.2)
                }
            }
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleSoundSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.18, green: 0.56, blue: 0.98),
                            Color(red: 0.05, green: 0.38, blue: 0.92)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleClipboardSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.18, green: 0.72, blue: 0.94),
                            Color(red: 0.02, green: 0.48, blue: 0.98)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.25), lineWidth: 0.5)
                )

            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleTimerSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.60, blue: 0.0),
                            Color(red: 0.96, green: 0.38, blue: 0.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.25), lineWidth: 0.5)
                )

            Image(systemName: "timer")
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Phase 3-7 Apple Symbol Views

struct AppleScreenshotSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.69, green: 0.32, blue: 0.87),
                            Color(red: 0.35, green: 0.34, blue: 0.84)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "camera.viewfinder")
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleMirrorSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.20, green: 0.78, blue: 0.35),
                            Color(red: 0.19, green: 0.69, blue: 0.78)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "video.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleFocusSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.35, green: 0.34, blue: 0.84),
                            Color(red: 0.21, green: 0.20, blue: 0.64)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "moon.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleEjectSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.28, green: 0.28, blue: 0.30),
                            Color(red: 0.17, green: 0.17, blue: 0.18)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 0.5)
                )

            Image(systemName: "eject.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

struct AppleCalendarSymbolView: View {
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private var dayString: String {
        Self.dayFormatter.string(from: Date())
    }

    private var weekdayString: String {
        Self.weekdayFormatter.string(from: Date()).uppercased()
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(white: 0.96))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 0.5)
                )

            VStack(spacing: 0) {
                // Red top header band
                Rectangle()
                    .fill(Color(red: 1.0, green: 0.23, blue: 0.19))
                    .frame(height: 14)
                    .overlay(
                        Text(weekdayString)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    )

                Spacer(minLength: 0)

                // Day number in center
                Text(dayString)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundColor(Color.black.opacity(0.85))

                Spacer(minLength: 0)
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Apple More Symbol View (Gray "..." Ellipsis Button)

struct AppleMoreSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.32),
                            Color(white: 0.20)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.26), lineWidth: 0.5)
                )

            Image(systemName: "ellipsis")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Spaces Symbol View (Desktop Spaces)

struct AppleSpacesSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.32),
                            Color(white: 0.20)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.26), lineWidth: 0.5)
                )

            Image(systemName: "square.split.2x1.fill")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - File Shelf Symbol View

struct AppleShelfSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.38, green: 0.32, blue: 0.86),
                            Color(red: 0.23, green: 0.17, blue: 0.68)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "tray.full.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Lock Screen Symbol View

struct AppleLockScreenSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.36, green: 0.38, blue: 0.44),
                            Color(red: 0.20, green: 0.22, blue: 0.28)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "lock.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Mute Symbol View

struct AppleMuteSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.28, blue: 0.24),
                            Color(red: 0.85, green: 0.16, blue: 0.14)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "speaker.slash.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Scribble Symbol View (Dark Glass Monochrome Contrast)

struct AppleScribbleSymbolView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.22),
                            Color(white: 0.10)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.5)
                )

            Image(systemName: "applepencil.and.scribble")
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: 46, height: 46)
        .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
    }
}

// MARK: - Quick Action Symbol Factory

@ViewBuilder
func quickActionSymbolView(for action: QuickActionType) -> some View {
    switch action {
    case .notes:
        AppleNotesSymbolView()
    case .reminders:
        AppleRemindersSymbolView()
    case .timer:
        AppleTimerSymbolView()
    case .sound:
        AppleSoundSymbolView()
    case .eject:
        AppleEjectSymbolView()
    case .focus:
        AppleFocusSymbolView()
    case .mirror:
        AppleMirrorSymbolView()
    case .screenshotOCR:
        AppleScreenshotSymbolView()
    case .spaces:
        AppleSpacesSymbolView()
    case .clipboard:
        AppleClipboardSymbolView()
    case .shelf:
        AppleShelfSymbolView()
    case .calendar:
        AppleCalendarSymbolView()
    case .lockScreen:
        AppleLockScreenSymbolView()
    case .mute:
        AppleMuteSymbolView()
    case .scribble:
        AppleScribbleSymbolView()
    }
}

// MARK: - Circular Action Item View (Dial Button with iOS Jiggle Wobble, Magnification Wave & Haptics)

struct CircularActionItemView<SymbolContent: View>: View {

    let title: String
    let helpText: String
    var size: CGFloat = 46.0
    var magnificationScale: CGFloat = 1.0
    var isEditMode: Bool = false
    var slotIndex: Int = 0
    var onLongPress: (() -> Void)? = nil
    var onEditTap: (() -> Void)? = nil
    var onResetToDefaults: (() -> Void)? = nil
    @ViewBuilder let symbol: () -> SymbolContent
    let action: () -> Void

    @State private var isPressed: Bool = false
    @State private var isJiggling: Bool = false
    @State private var isHovered: Bool = false
    @State private var longPressTriggered: Bool = false
    @State private var wasInEditModeAtPressDown: Bool = false

    private var phaseDelay: Double {
        Double(slotIndex % 4) * 0.035
    }

    private var effectiveScale: CGFloat {
        if isPressed {
            return magnificationScale * 0.90
        }
        if isEditMode && isHovered {
            return 1.06
        }
        return magnificationScale
    }

    private var currentJiggleAngle: Double {
        guard isEditMode else { return 0.0 }
        let baseAngle: Double = isJiggling ? 2.4 : -2.4
        let directionMultiplier: Double = (slotIndex % 2 == 0) ? 1.0 : -1.0
        return baseAngle * directionMultiplier
    }

    var body: some View {
        Button {
            if longPressTriggered {
                // Long press just activated edit mode; consume the mouse-up without firing actions
                longPressTriggered = false
                return
            }
            if wasInEditModeAtPressDown {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
                    onEditTap?()
                }
            } else {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                action()
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                symbol()
                    .scaleEffect(effectiveScale)
                    .shadow(
                        color: (magnificationScale > 1.02 || (isEditMode && isHovered))
                            ? Color.white.opacity(0.20)
                            : Color.black.opacity(0.22),
                        radius: (magnificationScale > 1.02 || (isEditMode && isHovered)) ? 6.0 : 2.0,
                        y: (magnificationScale > 1.02 || (isEditMode && isHovered)) ? 3.0 : 1.0
                    )

                if isEditMode {
                    ZStack {
                        Circle()
                            .fill(Color(white: 0.18).opacity(0.96))
                            .frame(width: 17, height: 17)
                            .overlay(
                                Circle()
                                    .stroke(Color.white.opacity(0.38), lineWidth: 0.75)
                            )
                            .shadow(color: Color.black.opacity(0.40), radius: 2, y: 1)

                        Image(systemName: "pencil")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .offset(x: 4, y: -4)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .rotationEffect(.degrees(currentJiggleAngle))
        }
        .buttonStyle(.plain)
        .help(isEditMode ? "Eylemi Değiştirmek İçin Tıkla" : helpText)
        .onHover { hovering in
            withAnimation(.spring(response: 0.20, dampingFraction: 0.80)) {
                isHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) {
                            isPressed = true
                        }
                        wasInEditModeAtPressDown = isEditMode
                        longPressTriggered = false
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                        isPressed = false
                    }
                }
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    if !isEditMode {
                        longPressTriggered = true
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                            isPressed = false
                        }
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
                            onLongPress?()
                        }
                    }
                }
        )
        .contextMenu {
            if !isEditMode {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
                        onLongPress?()
                    }
                } label: {
                    Label("Menüyü Düzenle", systemImage: "pencil.circle")
                }
            } else {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
                        onEditTap?()
                    }
                } label: {
                    Label("Eylemi Değiştir...", systemImage: "arrow.triangle.2.circlepath")
                }
            }

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    onResetToDefaults?()
                }
            } label: {
                Label("Varsayılanlara Sıfırla", systemImage: "arrow.counterclockwise")
            }
        }
        .onAppear {
            if isEditMode {
                startJiggle()
            }
        }
        .onChange(of: isEditMode) { _, edit in
            if edit {
                startJiggle()
            } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                    isJiggling = false
                }
            }
        }
    }

    private func startJiggle() {
        withAnimation(
            .easeInOut(duration: 0.12)
            .repeatForever(autoreverses: true)
            .delay(phaseDelay)
        ) {
            isJiggling = true
        }
    }
}

struct DesktopCardButtonStyle: ButtonStyle {
    let isHovered: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : (isHovered ? 1.012 : 1.0))
            .animation(.spring(response: 0.20, dampingFraction: 0.78), value: configuration.isPressed)
            .animation(.spring(response: 0.22, dampingFraction: 0.80), value: isHovered)
    }
}

// MARK: - Standard Apple Modal Close Button (Unified Modal Component)

struct NotchCloseButton: View {
    var tooltip: String = "Kapat"
    var action: () -> Void

    @State private var isHovered: Bool = false
    @State private var isPressed: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white.opacity(isHovered ? 1.0 : 0.85))
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(isHovered ? Color.white.opacity(0.22) : Color.white.opacity(0.12))
                        .overlay(
                            Circle()
                                .stroke(isHovered ? Color.white.opacity(0.35) : Color.white.opacity(0.20), lineWidth: 0.5)
                        )
                )
                .scaleEffect(isPressed ? 0.92 : (isHovered ? 1.05 : 1.0))
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                isHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) {
                            isPressed = true
                        }
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                        isPressed = false
                    }
                }
        )
    }
}

typealias ModalCloseButton = NotchCloseButton

// MARK: - Desktop Spaces Switcher View (Mission Control Spaces Switcher)

struct DesktopSpacesSwitcherView: View {

    @ObservedObject var viewModel: NotchViewModel
    let metrics: QuickActionMenuMetrics
    let onBack: () -> Void

    @State private var groups: [DisplaySpacesGroup] = []
    @State private var selectedGroupUUID: String = ""
    @State private var hoveredSpaceID: UInt64? = nil
    @State private var isFooterHovered: Bool = false
    @State private var isFooterPressed: Bool = false
    @State private var isAccessibilityTrusted: Bool = AXIsProcessTrusted()

    private let scrollEdgeBleed: CGFloat = 4.0

    private var activeSpaces: [DesktopSpace] {
        groups.first(where: { $0.displayUUID == selectedGroupUUID })?.spaces ?? []
    }

    private var cardSpacing: CGFloat {
        activeSpaces.count >= 4 ? 6.0 : 7.0
    }

    private var availableListHeight: CGFloat {
        let extraHeader: CGFloat = (!isAccessibilityTrusted ? 30.0 : 0.0) + (groups.count > 1 ? 30.0 : 0.0)
        return max(
            88.0,
            metrics.totalBodyHeight - metrics.topClearanceBelowCutout - metrics.bottomInnerPadding - 38.0 - 46.0 - extraHeader
        )
    }

    private var needsScroll: Bool {
        let count = activeSpaces.count
        guard count > 0 else { return false }
        let requiredHeight = CGFloat(count) * cardHeightForCount(count)
            + CGFloat(max(0, count - 1)) * cardSpacing
            + 4.0
        return requiredHeight > availableListHeight
    }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Header Bar (Symmetrical Back, Title, Close)
            headerBar
                .padding(.horizontal, metrics.horizontalInnerPadding)
                .padding(.bottom, 10)

            // MARK: - Accessibility Notice Pill (if permission required)
            if !isAccessibilityTrusted {
                accessibilityNoticePill
                    .padding(.horizontal, metrics.horizontalInnerPadding)
                    .padding(.bottom, 10)
            }

            // MARK: - Multi-Display Selector Tabs (if 2+ monitors)
            if groups.count > 1 {
                displayTabs
                    .padding(.horizontal, metrics.horizontalInnerPadding)
                    .padding(.bottom, 10)
            }

            // MARK: - Desktop Cards List
            if activeSpaces.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 22))
                        .foregroundColor(.white.opacity(0.40))
                    Text("Masaüstüler Aranıyor...")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.60))
                }
                .padding(.horizontal, metrics.horizontalInnerPadding)
                .frame(maxHeight: .infinity)
            } else if !needsScroll {
                // Non-scrollable fit: render directly without NSClipView so card borders are never sliced
                VStack(spacing: cardSpacing) {
                    ForEach(activeSpaces) { space in
                        desktopCard(for: space, height: cardHeightForCount(activeSpaces.count))
                    }
                }
                .padding(.horizontal, metrics.horizontalInnerPadding)
            } else {
                // Scrollable list with horizontal & vertical bleed + soft edge fade mask
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: cardSpacing) {
                        ForEach(activeSpaces) { space in
                            desktopCard(for: space, height: cardHeightForCount(activeSpaces.count))
                        }
                    }
                    .padding(.horizontal, scrollEdgeBleed)
                    .padding(.vertical, 5.0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, max(0, metrics.horizontalInnerPadding - scrollEdgeBleed))
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.025),
                            .init(color: .black, location: 0.90),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onHover { hovering in
                    viewModel.setHoveringInteractiveScrollZone(hovering)
                }
                .onDisappear {
                    viewModel.setHoveringInteractiveScrollZone(false)
                }
            }

            Spacer(minLength: 8)

            // MARK: - Footer Button: Mission Control (Apple Liquid Glass Pill)
            footerMissionControlButton
                .padding(.horizontal, metrics.horizontalInnerPadding)
        }
        .padding(.top, metrics.topCutoutHeight + metrics.topClearanceBelowCutout)
        .padding(.bottom, metrics.bottomInnerPadding)
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .top)
        .onAppear {
            refreshSpaces()
            isAccessibilityTrusted = AXIsProcessTrusted()
        }
        .onDisappear {
            viewModel.setHoveringInteractiveScrollZone(false)
        }
    }

    private func cardHeightForCount(_ count: Int) -> CGFloat {
        switch count {
        case 1:
            return 52.0
        case 2:
            return 48.0
        case 3:
            return 44.0
        default:
            return 41.0
        }
    }

    private var headerBar: some View {
        HStack(spacing: 0) {
            // Left: Back button to dial menu
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.90))
                    .frame(width: 28, height: 28)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(0.12))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
                    )
            }
            .buttonStyle(.plain)
            .help("Geri (Hızlı Erişim)")

            Spacer()

            // Center: Title + Subtitle
            VStack(spacing: 1.5) {
                Text("Masaüstüler")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)

                if !activeSpaces.isEmpty {
                    Text("\(activeSpaces.count) Alan")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.50))
                }
            }

            Spacer()

            // Right: Symmetrical placeholder balancing the back button
            Color.clear
                .frame(width: 28, height: 28)
        }
        .frame(height: 28)
    }

    private var accessibilityNoticePill: some View {
        Button {
            let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.80, blue: 0.0))
                Text("Geçiş için Erişilebilirlik İzni Ver")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.90))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color(red: 1.0, green: 0.80, blue: 0.0).opacity(0.18))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color(red: 1.0, green: 0.80, blue: 0.0).opacity(0.35), lineWidth: 0.75)
                    )
            )
        }
        .buttonStyle(.plain)
        .help("macOS Sistem Ayarları > Gizlilik ve Güvenlik > Erişilebilirlik iznini aç")
    }

    private var displayTabs: some View {
        HStack(spacing: 4) {
            ForEach(groups) { group in
                let isSelected = (group.displayUUID == selectedGroupUUID)
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        selectedGroupUUID = group.displayUUID
                    }
                } label: {
                    Text(group.displayName)
                        .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                        .foregroundColor(isSelected ? .white : .white.opacity(0.60))
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.22) : Color.white.opacity(0.06))
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(isSelected ? Color.white.opacity(0.35) : Color.white.opacity(0.10), lineWidth: 0.75)
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var footerMissionControlButton: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            viewModel.windowController?.notifyMissionControlLaunching()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "rectangle.3.group.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                Text("Mission Control'ü Aç")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            }
            .foregroundColor(.white.opacity(0.92))
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                Capsule(style: .continuous)
                    .fill(isFooterHovered ? Color.white.opacity(0.18) : Color.white.opacity(0.10))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isFooterHovered ? Color.white.opacity(0.32) : Color.white.opacity(0.16), lineWidth: 0.75)
                    )
            )
            .scaleEffect(isFooterPressed ? 0.985 : (isFooterHovered ? 1.012 : 1.0))
        }
        .buttonStyle(.plain)
        .help("Tüm masaüstüleri ve pencereleri görmek için Mission Control'ü aç")
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                isFooterHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isFooterPressed {
                        withAnimation(.easeOut(duration: 0.08)) {
                            isFooterPressed = true
                        }
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                        isFooterPressed = false
                    }
                }
        )
    }

    private func refreshSpaces() {
        let currentScreen = ScreenHelper.screen(containing: NSEvent.mouseLocation) ?? ScreenHelper.targetScreen
        let meta = SkyLightSpaceBridge.shared.displayMetadataSnapshot(for: currentScreen)
        DispatchQueue.global(qos: .userInitiated).async {
            let fetched = SkyLightSpaceBridge.shared.fetchAllSpaceGroups(
                targetUUID: meta.targetUUID,
                displayNames: meta.displayNames
            )
            DispatchQueue.main.async {
                if self.groups != fetched {
                    self.groups = fetched
                }
                if self.selectedGroupUUID.isEmpty || !fetched.contains(where: { $0.displayUUID == self.selectedGroupUUID }) {
                    let nextUUID = fetched.first(where: { $0.isTargetDisplay })?.displayUUID ?? fetched.first?.displayUUID ?? ""
                    if self.selectedGroupUUID != nextUUID {
                        self.selectedGroupUUID = nextUUID
                    }
                }
            }
        }
    }

    private func desktopCard(for space: DesktopSpace, height: CGFloat) -> some View {
        let isHovered = (hoveredSpaceID == space.id)

        return Button {
            handleSelectSpace(space)
        } label: {
            HStack(spacing: 9) {
                // Desktop Number / Icon Squircle
                cardIcon(for: space)

                // Desktop Name & Subtitle
                cardLabel(for: space)

                Spacer(minLength: 4)

                // Current indicator or Arrow
                cardStatus(for: space, isHovered: isHovered)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(cardBackground(isCurrent: space.isCurrent, isHovered: isHovered))
        }
        .buttonStyle(DesktopCardButtonStyle(isHovered: isHovered))
        .help(space.isCurrent ? "Şu an bu masaüstündesiniz" : "\(space.name) masaüstüne geç")
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                hoveredSpaceID = hovering ? space.id : nil
            }
        }
    }

    @ViewBuilder
    private func cardIcon(for space: DesktopSpace) -> some View {
        let colors: [Color] = space.isCurrent
            ? [Color(red: 0.15, green: 0.50, blue: 1.0), Color(red: 0.10, green: 0.38, blue: 0.88)]
            : [Color.white.opacity(0.18), Color.white.opacity(0.10)]

        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(space.isCurrent ? Color.white.opacity(0.40) : Color.white.opacity(0.18), lineWidth: 0.75)
                )

            if space.isFullscreenApp {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
            } else {
                Text("\(space.index)")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            }
        }
        .frame(width: 28, height: 28)
    }

    @ViewBuilder
    private func cardLabel(for space: DesktopSpace) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            Text(space.name)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)

            Text(space.isCurrent ? "Şu anki masaüstü" : (space.isFullscreenApp ? "Tam Ekran Uygulama" : "Geçiş için tıkla"))
                .font(.system(size: 9.5, weight: .regular))
                .foregroundColor(.white.opacity(space.isCurrent ? 0.72 : 0.45))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func cardStatus(for space: DesktopSpace, isHovered: Bool) -> some View {
        if !space.isCurrent {
            Image(systemName: isHovered ? "arrow.right.circle.fill" : "chevron.right")
                .font(.system(size: isHovered ? 14 : 11, weight: .semibold))
                .foregroundColor(isHovered ? .white : .white.opacity(0.35))
                .offset(x: isHovered ? 2 : 0)
        }
    }

    @ViewBuilder
    private func cardBackground(isCurrent: Bool, isHovered: Bool) -> some View {
        let fillColor: Color = isCurrent
            ? Color.blue.opacity(0.20)
            : (isHovered ? Color.white.opacity(0.14) : Color.white.opacity(0.07))

        let strokeColor: Color = isCurrent
            ? Color.blue.opacity(0.55)
            : Color.white.opacity(isHovered ? 0.24 : 0.12)

        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: isCurrent ? 1.0 : 0.75)
            )
    }

    private func handleSelectSpace(_ space: DesktopSpace) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        // Already on this space — just dismiss cleanly
        if space.isCurrent {
            viewModel.collapseToIdleOrCompact()
            return
        }

        let targetSpace = space
        let spacesList = activeSpaces

        // Step 1: Dismiss the notch panel immediately so DynamicNotch releases keyboard/mouse
        // focus back to the system before the space transition runs.
        viewModel.collapseToIdleOrCompact()

        // Step 2: Perform the safe native space transition after the notch window closes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            SkyLightSpaceBridge.shared.switchToSpaceSafely(
                targetSpace: targetSpace,
                allSpaces: spacesList
            )
        }
    }
}

// MARK: - Quick Action Menu View (iOS 26 / macOS 26 Liquid Glass Control Center Host)

struct SquareActionMenuView: View {

    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var controlCenterManager = ControlCenterManager.shared

    private var metrics: QuickActionMenuMetrics {
        QuickActionMenuGeometryEngine.calculate(screen: ScreenHelper.targetScreen)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if viewModel.isShowingSpacesSubpanel {
                DesktopSpacesSwitcherView(
                    viewModel: viewModel,
                    metrics: metrics,
                    onBack: {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.66)) {
                            viewModel.isShowingSpacesSubpanel = false
                        }
                    }
                )
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.94)),
                        removal: .opacity.combined(with: .scale(scale: 0.94))
                    )
                )
            } else {
                ControlCenterGridView(
                    viewModel: viewModel,
                    manager: controlCenterManager,
                    metrics: metrics
                )
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .scale(scale: 0.96))
                    )
                )
            }
        }
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .top)
        .onDisappear {
            viewModel.setKeyFocus(false)
            if controlCenterManager.isBusyEditing {
                controlCenterManager.exitEditMode()
            }
        }
    }
}

// MARK: - Action Picker Sheet View (Control Center Tool Catalog Modal)

struct ActionPickerSheetView: View {

    @ObservedObject var actionManager: QuickActionManager
    let slotIndex: Int

    private var currentAssignedAction: QuickActionType {
        if slotIndex == 8 {
            return actionManager.centerSlot
        }
        if slotIndex >= 0 && slotIndex < actionManager.radialSlots.count {
            return actionManager.radialSlots[slotIndex]
        }
        return .spaces
    }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        ZStack {
            // Dark Frosted Glass backdrop
            RoundedRectangle(cornerRadius: 38, style: .continuous)
                .fill(Color(white: 0.10).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 38, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.6)
                )
                .shadow(color: Color.black.opacity(0.45), radius: 14, y: 4)

            VStack(spacing: 6) {
                // Header Bar
                HStack(spacing: 8) {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            actionManager.selectedSlotForPicker = nil
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.90))
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.12))
                                    .overlay(Circle().stroke(Color.white.opacity(0.20), lineWidth: 0.5))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Geri")

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Araç Seçin")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)

                        Text(slotIndex == 8 ? "Merkez Düğme Eylemi" : "Slot \(slotIndex + 1) Eylemi")
                            .font(.system(size: 9.5, weight: .regular))
                            .foregroundColor(.white.opacity(0.55))
                    }

                    Spacer()

                    // Close Button
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            actionManager.selectedSlotForPicker = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.80))
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Kapat")
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)

                // Scrollable Grid of All 14 Actions
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(QuickActionType.allCases) { action in
                            let isSelected = (action == currentAssignedAction)
                            ActionPickerCell(
                                action: action,
                                isSelected: isSelected
                            ) {
                                actionManager.setSlot(index: slotIndex, action: action)
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                    actionManager.selectedSlotForPicker = nil
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(width: 260, height: 260)
        .clipped()
    }
}

// MARK: - Action Picker Cell

struct ActionPickerCell: View {
    let action: QuickActionType
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovered: Bool = false
    @State private var isPressed: Bool = false

    var body: some View {
        Button {
            onSelect()
        } label: {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    quickActionSymbolView(for: action)
                        .scaleEffect(34.0 / 46.0)
                        .frame(width: 34, height: 34)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(isSelected ? Color.blue : (isHovered ? Color.white.opacity(0.35) : Color.clear), lineWidth: isSelected ? 2 : 1)
                        )

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.blue)
                            .background(Circle().fill(Color.white).frame(width: 9, height: 9))
                            .offset(x: 4, y: -4)
                    }
                }

                Text(action.title)
                    .font(.system(size: 9.5, weight: isSelected ? .bold : .medium, design: .rounded))
                    .foregroundColor(isSelected ? .white : .white.opacity(isHovered ? 1.0 : 0.82))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovered ? Color.white.opacity(0.10) : Color.clear)
            )
            .scaleEffect(isPressed ? 0.94 : (isHovered ? 1.04 : 1.0))
        }
        .buttonStyle(.plain)
        .help(action.helpText)
        .onHover { hovering in
            withAnimation(.spring(response: 0.20, dampingFraction: 0.80)) {
                isHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) { isPressed = true }
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) { isPressed = false }
                }
        )
    }
}

// MARK: - Square Action Item View (Symbol + Typography Label)

struct SquareActionItemView<SymbolContent: View>: View {

    let title: String
    let helpText: String
    var itemWidth: CGFloat = 66.0
    @ViewBuilder let symbol: () -> SymbolContent
    let action: () -> Void

    @State private var isHovered: Bool = false
    @State private var isPressed: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            VStack(spacing: 6) {
                symbol()
                    .scaleEffect(isPressed ? 0.92 : (isHovered ? 1.06 : 1.0))

                Text(title)
                    .font(.system(size: 10.5, weight: .medium, design: .default))
                    .foregroundColor(isHovered ? .white : .white.opacity(0.82))
                    .lineLimit(1)
            }
            .frame(width: itemWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.75)) {
                isHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) {
                            isPressed = true
                        }
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                        isPressed = false
                    }
                }
        )
    }
}

// MARK: - Standby Expanded View (Shown on Hover when Idle)

struct StandbyExpandedView: View {

    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        HStack(spacing: 14) {
            // Left: Media Quick Control
            Button {
                viewModel.mediaObserver.togglePlayPause()
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 42, height: 42)

                        Image(systemName: "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Medya Oynatıcı")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)

                        Text("Oynatmak için tıkla")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 8)

            // Right: Live Battery Pill & Settings Gear
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: viewModel.batteryObserver.isCharging ? "bolt.fill" : "battery.100")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(viewModel.batteryObserver.isCharging ? .yellow : .green)

                    Text("%\(viewModel.batteryObserver.percentage)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.85))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.10))
                )

                Button {
                    viewModel.onOpenSettings?()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.70))
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.10))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Screen Recording Views (Live Activity & Compact Wing)

struct ScreenRecordingWingDot: View {
    var size: CGFloat = 8.0
    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.notchRed.opacity(isPulsing ? 0.35 : 0.14))
                .frame(width: size + 9.0, height: size + 9.0)
                .scaleEffect(isPulsing ? 1.15 : 0.88)

            Circle()
                .fill(Color.notchRed)
                .frame(width: size, height: size)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
    }
}

struct ScreenRecordingLiveActivityView: View {
    let startDate: Date
    let onStop: () -> Void

    @State private var isHoveringStop = false
    @State private var pulse = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // Pulsing recording badge
            ZStack {
                Circle()
                    .fill(Color.notchRed.opacity(pulse ? 0.28 : 0.14))
                    .frame(width: 32, height: 32)
                    .scaleEffect(pulse ? 1.08 : 0.92)

                Circle()
                    .fill(Color.notchRed)
                    .frame(width: 12, height: 12)
            }
            .animation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true), value: pulse)
            .onAppear { pulse = true }

            // Title & Live Elapsed Duration
            VStack(alignment: .leading, spacing: 2) {
                Text("Ekran Kaydediliyor")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                TimelineView(.periodic(from: startDate, by: 1.0)) { context in
                    let elapsed = max(0, context.date.timeIntervalSince(startDate))
                    let hours = Int(elapsed) / 3600
                    let minutes = (Int(elapsed) % 3600) / 60
                    let seconds = Int(elapsed) % 60
                    let formatted = hours > 0
                        ? String(format: "%02d:%02d:%02d", hours, minutes, seconds)
                        : String(format: "%02d:%02d", minutes, seconds)
                    Text(formatted)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Color(red: 1.0, green: 0.35, blue: 0.30))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            // Tactile Stop Button
            Button(action: onStop) {
                HStack(spacing: 5) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 8.5, weight: .bold))
                    Text("Durdur")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(isHoveringStop ? Color.notchRed : Color.notchRed.opacity(0.85))
                )
                .shadow(color: Color.notchRed.opacity(isHoveringStop ? 0.45 : 0.20), radius: 4, y: 1)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringStop = $0 }
        }
    }
}

struct FocusAlertView: View {
    let isActive: Bool

    private var accentColor: Color {
        isActive ? .indigo : .gray
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.22))
                    .frame(width: 34, height: 34)

                Image(systemName: isActive ? "moon.fill" : "moon")
                    .font(.system(size: 17.5, weight: .semibold))
                    .foregroundColor(accentColor)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text("Rahatsız Etmeyin")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(isActive ? "Odak modu etkin" : "Odak modu kapatıldı")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isActive ? .indigo.opacity(0.95) : .white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }
}

struct MuteAlertView: View {
    let isMuted: Bool

    private var accentColor: Color {
        isMuted ? .red : .green
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 34, height: 34)

                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 17.5, weight: .semibold))
                    .foregroundColor(accentColor)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text(isMuted ? "Sessize Alındı" : "Ses Açıldı")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(isMuted ? "Sistem sesi kapatıldı" : "Sistem sesi etkin")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isMuted ? .red.opacity(0.90) : .white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Camera Mirror (AVFoundation Live Preview HUD)

final class CameraCaptureManager: NSObject, ObservableObject {
    static let shared = CameraCaptureManager()

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.dynamicnotch.cameraSessionQueue", qos: .userInitiated)
    private var currentInput: AVCaptureDeviceInput?

    @Published var isRunning = false
    @Published var hasPermission = false
    @Published var permissionDenied = false
    @Published var sessionRunID = UUID()

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionRuntimeError(_:)),
            name: .AVCaptureSessionRuntimeError,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionWasInterrupted(_:)),
            name: .AVCaptureSessionWasInterrupted,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded(_:)),
            name: .AVCaptureSessionInterruptionEnded,
            object: session
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func sessionRuntimeError(_ notification: Notification) {
        if let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError {
            print("[CameraCaptureManager] Capture session runtime error: \(error.localizedDescription)")
        }
        startSession()
    }

    @objc private func sessionWasInterrupted(_ notification: Notification) {
        print("[CameraCaptureManager] Camera session was interrupted")
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        print("[CameraCaptureManager] Camera session interruption ended")
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.session.isRunning {
                self.session.startRunning()
                DispatchQueue.main.async {
                    self.isRunning = self.session.isRunning
                }
            }
        }
    }

    func checkPermissionAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async {
                self.hasPermission = true
                self.permissionDenied = false
            }
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.hasPermission = granted
                    self?.permissionDenied = !granted
                    if granted {
                        self?.startSession()
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.hasPermission = false
                self.permissionDenied = true
                self.isRunning = false
            }
        @unknown default:
            DispatchQueue.main.async {
                self.permissionDenied = true
                self.isRunning = false
            }
        }
    }

    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }

            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(.high) {
                self.session.sessionPreset = .high
            } else {
                self.session.sessionPreset = .medium
            }

            // Always tear down existing inputs before establishing a fresh hardware stream on macOS
            for input in self.session.inputs {
                self.session.removeInput(input)
            }
            self.currentInput = nil

            let deviceTypes: [AVCaptureDevice.DeviceType]
            if #available(macOS 14.0, *) {
                deviceTypes = [.builtInWideAngleCamera, .continuityCamera, .external]
            } else {
                deviceTypes = [.builtInWideAngleCamera, .externalUnknown]
            }

            let discoverySession = AVCaptureDevice.DiscoverySession(
                deviceTypes: deviceTypes,
                mediaType: .video,
                position: .unspecified
            )

            let device = discoverySession.devices.first(where: { $0.position == .front })
                ?? discoverySession.devices.first(where: { $0.deviceType == .builtInWideAngleCamera })
                ?? discoverySession.devices.first
                ?? AVCaptureDevice.default(for: .video)

            if let device = device {
                do {
                    let input = try AVCaptureDeviceInput(device: device)
                    if self.session.canAddInput(input) {
                        self.session.addInput(input)
                        self.currentInput = input
                    }
                } catch {
                    print("[CameraCaptureManager] Unable to add video input: \(error)")
                }
            }

            self.session.commitConfiguration()

            if !self.session.isRunning {
                self.session.startRunning()
            }

            let running = self.session.isRunning
            DispatchQueue.main.async {
                self.sessionRunID = UUID()
                self.isRunning = running
            }
        }
    }

    func stopSession() {
        DispatchQueue.main.async {
            self.isRunning = false
        }

        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }

            self.session.beginConfiguration()
            for input in self.session.inputs {
                self.session.removeInput(input)
            }
            self.currentInput = nil
            self.session.commitConfiguration()

            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }
}

final class CameraVideoNSView: NSView {
    var previewLayer: AVCaptureVideoPreviewLayer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    override func layout() {
        super.layout()
        if let previewLayer = previewLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewLayer.frame = bounds
            CATransaction.commit()
        }
    }
}

struct CameraPreviewLayerView: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraVideoNSView {
        let view = CameraVideoNSView()
        view.wantsLayer = true

        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        if let connection = previewLayer.connection {
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            connection.isEnabled = true
        }

        view.layer?.addSublayer(previewLayer)
        view.previewLayer = previewLayer
        return view
    }

    func updateNSView(_ nsView: CameraVideoNSView, context: Context) {
        if let previewLayer = nsView.previewLayer {
            if previewLayer.session != session {
                previewLayer.session = session
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewLayer.frame = nsView.bounds
            CATransaction.commit()

            if let connection = previewLayer.connection {
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = true
                }
                if !connection.isEnabled {
                    connection.isEnabled = true
                }
            }
        }
    }
}

struct CameraMirrorView: View {
    @ObservedObject private var cameraManager = CameraCaptureManager.shared
    let onDismiss: () -> Void

    @State private var pulseGreen = false

    private let contentWidth: CGFloat = 400.0
    private let videoHeight: CGFloat = 250.0
    private let cornerRadius: CGFloat = 16.0

    var body: some View {
        VStack(spacing: 10) {
            // Header bar (Apple Standard Modal Header - Perfectly aligned flush with video edges)
            HStack(alignment: .center) {
                // Left: Camera Icon Squircle + Title & Status
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(Color.white.opacity(0.20), lineWidth: 0.5)
                            )
                        Image(systemName: "camera.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 24, height: 24)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text("Kamera Aynası")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)

                            Circle()
                                .fill(Color(red: 0.20, green: 0.78, blue: 0.35))
                                .frame(width: 6, height: 6)
                                .scaleEffect(pulseGreen ? 1.25 : 0.85)
                                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulseGreen)
                        }

                        Text(cameraManager.permissionDenied ? "İzin Gerekli" : (cameraManager.isRunning ? "Canlı Önizleme" : "Kamera Başlatılıyor..."))
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.50))
                    }
                }

                Spacer()

                // Right: Apple Modal Close Button (Aligned flush with right edge of video preview)
                NotchCloseButton {
                    cameraManager.stopSession()
                    onDismiss()
                }
            }
            .frame(width: contentWidth, height: 28)

            // Video Preview Frame (Concentric High-Def Mirror)
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.70))

                if cameraManager.permissionDenied {
                    VStack(spacing: 8) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundColor(.white.opacity(0.50))

                        Text("Kamera İzni Gerekli")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)

                        Text("Kamera aynasını kullanabilmek için Sistem Ayarları'ndan izin verin.")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundColor(.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        Button {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Text("Ayarları Aç")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.white.opacity(0.20)))
                                .overlay(Capsule().stroke(Color.white.opacity(0.30), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                } else if cameraManager.isRunning {
                    CameraPreviewLayerView(session: cameraManager.session)
                        .id(cameraManager.sessionRunID)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                } else {
                    VStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.85)
                            .progressViewStyle(CircularProgressViewStyle(tint: .white.opacity(0.85)))

                        Text("Kamera Başlatılıyor...")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }
            }
            .frame(width: contentWidth, height: videoHeight)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 0.5)
            )
        }
        .frame(width: contentWidth)
        .onAppear {
            pulseGreen = true
            cameraManager.checkPermissionAndStart()
        }
        .onDisappear {
            cameraManager.stopSession()
        }
    }
}

// MARK: - Shortcuts Dynamic Island Live Activity & Completion HUD

struct ShortcutCompactProgressRing: View {
    var size: CGFloat = 16.5
    var lineWidth: CGFloat = 2.0
    var accentColor: Color = Color(red: 0.42, green: 0.36, blue: 0.96)

    @State private var isSpinning = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(accentColor.opacity(0.24), lineWidth: lineWidth)
                .frame(width: size, height: size)

            Circle()
                .trim(from: 0.08, to: 0.72)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.95), accentColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .frame(width: size, height: size)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(.linear(duration: 0.95).repeatForever(autoreverses: false), value: isSpinning)
        }
        .onAppear {
            isSpinning = true
        }
        .onDisappear {
            isSpinning = false
        }
    }
}

struct ShortcutExecutionLiveActivityView: View {
    let item: ShortcutExecutionItem
    let onStop: () -> Void

    @State private var isHoveringStop = false

    private let shortcutPurpleStart = Color(red: 0.39, green: 0.34, blue: 0.97)
    private let shortcutPurpleEnd   = Color(red: 0.24, green: 0.18, blue: 0.88)
    private let subtitleLavender    = Color(red: 0.67, green: 0.62, blue: 1.00)

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [shortcutPurpleStart, shortcutPurpleEnd],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 34, height: 34)
                    .shadow(color: shortcutPurpleStart.opacity(0.42), radius: 4, y: 1.5)

                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)

                ZStack {
                    Circle()
                        .fill(Color.black)
                        .frame(width: 14, height: 14)

                    ShortcutCompactProgressRing(size: 11, lineWidth: 1.6, accentColor: subtitleLavender)
                }
                .offset(x: 3, y: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                TimelineView(.periodic(from: item.startedAt, by: 1.0)) { context in
                    let elapsed = max(0, Int(context.date.timeIntervalSince(item.startedAt)))
                    let formatted = String(format: "%d:%02d", elapsed / 60, elapsed % 60)
                    Text("Çalıştırılıyor · \(formatted)")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(subtitleLavender)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Button(action: onStop) {
                Text("Durdur")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.42, blue: 0.38))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color(red: 1.0, green: 0.27, blue: 0.23).opacity(isHoveringStop ? 0.28 : 0.20))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        Color(red: 1.0, green: 0.36, blue: 0.32).opacity(isHoveringStop ? 0.42 : 0.28),
                                        lineWidth: 0.75
                                    )
                            )
                    )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.14)) {
                    isHoveringStop = hovering
                }
            }
        }
        .frame(height: 52)
    }
}

struct ShortcutExecutionAlertView: View {
    let item: ShortcutExecutionItem
    let onDismiss: () -> Void

    @State private var didCopyOutput = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private let shortcutPurpleStart = Color(red: 0.39, green: 0.34, blue: 0.97)
    private let shortcutPurpleEnd   = Color(red: 0.24, green: 0.18, blue: 0.88)
    private let subtitleLavender    = Color(red: 0.67, green: 0.62, blue: 1.00)

    private var isFailed: Bool {
        item.phase == .failed
    }

    private var statusTitle: String {
        if isFailed { return "Kestirme Başarısız" }
        return item.usedURLSchemeFallback ? "Kestirmeler'de Açıldı" : "Kestirme Tamamlandı"
    }

    var body: some View {
        let output = item.trimmedOutput
        let hasOutput = (output != nil)

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [shortcutPurpleStart, shortcutPurpleEnd],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 34, height: 34)
                        .shadow(color: shortcutPurpleStart.opacity(0.40), radius: 4, y: 1.5)

                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)

                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 14, height: 14)

                        Image(systemName: isFailed ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(isFailed ? .notchRed : Color(red: 0.20, green: 0.82, blue: 0.40))
                    }
                    .offset(x: 3, y: 3)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Text(item.name)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(isFailed ? .notchRed.opacity(0.90) : subtitleLavender)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button(action: onDismiss) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 24, height: 24)

                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.60))
                    }
                }
                .buttonStyle(.plain)
            }

            if let output {
                HStack(spacing: 6) {
                    Text(output)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.88))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if let url = item.detectedURL {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            NSWorkspace.shared.open(url)
                            onDismiss()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.up.forward")
                                    .font(.system(size: 8.5, weight: .bold))
                                Text("Aç")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule(style: .continuous).fill(shortcutPurpleStart.opacity(0.85)))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        copyOutput(output)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: didCopyOutput ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(didCopyOutput ? "Kopyalandı" : "Kopyala")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(didCopyOutput ? .black.opacity(0.90) : .white.opacity(0.92))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(didCopyOutput ? Color(red: 0.20, green: 0.82, blue: 0.40) : Color.white.opacity(0.14))
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                        )
                )
            }
        }
        .frame(height: hasOutput ? 84 : 52)
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private func copyOutput(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        withAnimation(.easeOut(duration: 0.16)) {
            didCopyOutput = true
        }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                didCopyOutput = false
            }
        }
    }
}

