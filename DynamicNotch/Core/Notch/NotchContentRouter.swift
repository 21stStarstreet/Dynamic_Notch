// NotchContentRouter.swift
// DynamicNotch / Core / Notch
//
// Maps the current NotchState to the corresponding feature SwiftUI View when
// the notch is expanded (either via mouse hover or a transient Alert).

import SwiftUI
import AppKit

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
