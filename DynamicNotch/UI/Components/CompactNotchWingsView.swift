// CompactNotchWingsView.swift
// DynamicNotch / UI / Components
//
// Left & Right Mini Icons Beside the Physical Notch (or inside Floating Capsule)

import SwiftUI
import AppKit

struct CompactNotchWingsView: View {

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
    @ObservedObject var viewModel: NotchViewModel
    let cutoutWidth: CGFloat
    let barHeight: CGFloat
    var isFloating: Bool = false

    private let wingWidth: CGFloat = NotchPositionCalculator.compactWingWidth

    private var isShowingLockWings: Bool {
        (viewModel.isScreenLocked || viewModel.isLockScreenUnlocking)
            && viewModel.currentAlert == nil
    }

    private var isShowingWings: Bool {
        viewModel.hasActiveContent
            && !viewModel.isExpanded
            && !viewModel.isCompactWingsSwappingOut
            && !viewModel.isMenuBarDodging
            && (viewModel.displayedCompactActivity != nil || viewModel.isScreenLocked || viewModel.isLockScreenUnlocking)
    }

    private var activityContent: NotchState.ContentType? {
        viewModel.displayedCompactActivity ?? viewModel.activeLiveActivity
    }

    var body: some View {
        HStack(spacing: 0) {
            leftWingContent
                .id(activityContent?.kindIdentifier ?? "empty-left")
                .lineLimit(1)
                .truncationMode(.tail)
                .transition(.scale(scale: 0.70).combined(with: .opacity))
                .frame(width: isFloating ? 28 : wingWidth, height: barHeight, alignment: .center)
                .padding(.leading, isFloating ? 10 : 0)
                .scaleEffect(isShowingWings ? 1.0 : 0.45, anchor: .trailing)
                .offset(x: isShowingWings ? 0 : (isFloating ? -8 : wingWidth * 0.78))
                .opacity(isShowingWings ? 1.0 : 0.0)

            if !isFloating {
                Spacer(minLength: cutoutWidth)
                    .frame(width: cutoutWidth)
            } else {
                Spacer(minLength: 0)
            }

            rightWingContent
                .id(activityContent?.kindIdentifier ?? "empty-right")
                .lineLimit(1)
                .truncationMode(.tail)
                .transition(.scale(scale: 0.70).combined(with: .opacity))
                .frame(width: isFloating ? 28 : wingWidth, height: barHeight, alignment: .center)
                .padding(.trailing, isFloating ? 10 : 0)
                .scaleEffect(isShowingWings ? 1.0 : 0.45, anchor: .leading)
                .offset(x: isShowingWings ? 0 : (isFloating ? 8 : -wingWidth * 0.78))
                .opacity(isShowingWings ? 1.0 : 0.0)
        }
        .offset(y: isFloating ? 1.0 : 0)
    }

    @ViewBuilder
    private var leftWingContent: some View {
        if isShowingLockWings {
            Image(systemName: viewModel.isLockScreenUnlocking ? "lock.open.fill" : "lock.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(viewModel.isLockScreenUnlocking ? .notchGreen : .white)
                .contentTransition(.symbolEffect(.replace))
        } else {
            switch activityContent {
            case .nowPlaying(let info):
                AlbumArtView(
                    image: info.artwork,
                    isPlaying: info.isPlaying,
                    size: 19,
                    cornerRadius: 5
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.mediaObserver.openActiveMediaApp(for: info)
                }

        case .download(let primary, let all):
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(Color.notchBlue.opacity(0.20))
                        .frame(width: 20, height: 20)

                    Image(systemName: DownloadProgressView.fileIcon(for: primary.filename))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.notchBlue)
                }

                if all.count > 1 {
                    Text("\(all.count)")
                        .font(.system(size: 6.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 2.5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(Color.notchBlue)
                        )
                        .offset(x: 3, y: 3)
                }
            }

        case .batteryCharging:
            Image(systemName: "bolt.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.notchGreen)

        case .batteryFull:
            Image(systemName: "battery.100.bolt")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.notchGreen)

        case .bluetoothConnected(let name):
            ZStack {
                Circle()
                    .fill(Color.notchBlue.opacity(0.22))
                    .frame(width: 20, height: 20)

                BluetoothDeviceIconView(deviceName: name, fontSize: 11.5)
                    .foregroundColor(.notchBlue)
            }

        case .bluetoothDisconnected(let name):
            ZStack {
                Circle()
                    .fill(Color.gray.opacity(0.22))
                    .frame(width: 20, height: 20)

                BluetoothDeviceIconView(deviceName: name, fontSize: 11.5)
                    .foregroundColor(.gray)
            }

        case .wifiConnected:
            Image(systemName: "wifi")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.notchGreen)

        case .wifiDisconnected:
            Image(systemName: "wifi.slash")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.notchRed)

        case .vpnConnected:
            Image(systemName: "network.badge.shield.half.filled")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.notchIndigo)

        case .focusChanged(let isActive):
            ZStack {
                Circle()
                    .fill((isActive ? Color.notchIndigo : Color.gray).opacity(0.22))
                    .frame(width: 20, height: 20)

                Image(systemName: isActive ? "moon.fill" : "moon")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(isActive ? .notchIndigo : .gray)
            }

        case .muted(let isMuted):
            let vol = viewModel.volumeObserver.volume
            let isEffectiveMuted = isMuted || vol <= 0.005
            Image(systemName: volumeIcon(for: vol, isMuted: isEffectiveMuted))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(isEffectiveMuted ? .notchRed : .white)
                .contentTransition(.symbolEffect(.replace))

        case .volumeChange(let vol):
            let isEffectiveMuted = vol <= 0.005
            Image(systemName: volumeIcon(for: vol, isMuted: isEffectiveMuted))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(isEffectiveMuted ? .notchRed : .white)
                .contentTransition(.symbolEffect(.replace))

        case .brightnessChange(let b):
            Image(systemName: brightnessIcon(for: b))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .contentTransition(.symbolEffect(.replace))

        case .keyboardBrightnessChange(let b):
            Image(systemName: b <= 0.01 ? "keyboard" : "keyboard.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .contentTransition(.symbolEffect(.replace))

        case .screenRecording:
            ScreenRecordingWingDot()

        case .timer(let item):
            if item.isPaused || item.isExpired || !isNotchContentVisible {
                timerLeftWingBadge(for: item, at: Date())
            } else {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    timerLeftWingBadge(for: item, at: context.date)
                }
            }

        case .noInternet:
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(Color(red: 0.98, green: 0.58, blue: 0.12))

        case .clipboard:
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(Color(red: 0.35, green: 0.65, blue: 1.0))

        case .shelf:
            ZStack {
                Circle()
                    .fill(Color(red: 0.22, green: 0.62, blue: 1.0).opacity(0.20))
                    .frame(width: 20, height: 20)

                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Color(red: 0.22, green: 0.62, blue: 1.0))
            }

        case .externalDrive(let drives):
            if let drive = drives.first {
                ZStack {
                    Circle()
                        .fill(drive.driveType.accentColor.opacity(0.20))
                        .frame(width: 20, height: 20)

                    Image(systemName: drive.driveType.iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(drive.driveType.accentColor)
                }
            }

        case .externalDriveEjected:
            ZStack {
                Circle()
                    .fill(Color.notchGreen.opacity(0.20))
                    .frame(width: 20, height: 20)

                Image(systemName: "eject.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.notchGreen)
            }

        case .shortcutRunning:
            ZStack {
                Circle()
                    .fill(Color(red: 0.42, green: 0.36, blue: 0.96).opacity(0.24))
                    .frame(width: 20, height: 20)

                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(red: 0.64, green: 0.58, blue: 1.0))
            }

        case .shortcutCompleted(let item):
            let badgeColor: Color = item.phase == .failed ? .notchRed : .notchGreen
            ZStack {
                Circle()
                    .fill(badgeColor.opacity(0.22))
                    .frame(width: 20, height: 20)

                Image(systemName: item.phase == .failed ? "xmark" : "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(badgeColor)
            }

        case .calendarEvent(let event), .calendarAlert(let event):
            ZStack {
                Circle()
                    .fill((event.conferencePlatform?.accentColor ?? event.calendarColor).opacity(0.20))
                    .frame(width: 20, height: 20)

                Image(systemName: event.conferencePlatform?.iconName ?? "calendar")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(event.conferencePlatform?.accentColor ?? event.calendarColor)
            }

        case .hotspot, .hotspotLowBattery:
            Image(systemName: "personalhotspot")
                .font(.system(size: 13.0, weight: .semibold))
                .foregroundColor(.notchGreen)

        default:
            EmptyView()
        }
    }
}

    @ViewBuilder
    private var rightWingContent: some View {
        if isShowingLockWings {
            Text(viewModel.isLockScreenUnlocking
                ? (Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Açıldı" : "Unlocked")
                : (Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Kilitli" : "Locked"))
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(viewModel.isLockScreenUnlocking ? .notchGreen : .white.opacity(0.88))
                .lineLimit(1)
                .contentTransition(.numericText())
        } else {
            switch activityContent {
            case .nowPlaying(let info):
                AudioVisualizerView(
                    isPlaying: info.isPlaying,
                    tint: info.accentColor,
                    trackInfo: info,
                    isCompact: true
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.mediaObserver.openActiveMediaApp(for: info)
                }

        case .download(let primary, _):
            if primary.totalBytes > 0 {
                Text("%\(Int(round(primary.progress * 100)))")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.notchBlue)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentTransition(.numericText())
            } else {
                Text(DownloadObserver.formatCompactBytes(primary.downloadedBytes))
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundColor(.notchBlue)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

        case .batteryCharging:
            Text("%\(viewModel.batteryObserver.percentage)")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundColor(.notchGreen)
                .lineLimit(1)
                .truncationMode(.tail)

        case .batteryFull:
            Text("%100")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.notchGreen)
                .lineLimit(1)
                .truncationMode(.tail)

        case .bluetoothConnected(let name):
            if let battery = viewModel.bluetoothObserver.batteryPercentage(for: name) {
                CircularBatteryView(percentage: battery, size: 19, lineWidth: 2.0)
            } else {
                Text("Bağlı")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundColor(.notchBlue)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

        case .bluetoothDisconnected:
            Text("Kesildi")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.65))
                .lineLimit(1)
                .truncationMode(.tail)

        case .wifiConnected:
            Text(Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Bağlandı" : "Connected")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(.notchGreen)
                .lineLimit(1)
                .truncationMode(.tail)

        case .wifiDisconnected:
            Text(Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Kesildi" : "Disconnected")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.notchRed)
                .lineLimit(1)
                .truncationMode(.tail)

        case .vpnConnected(_, let date):
            VPNUptimeView(connectedDate: date, isCompact: true)

        case .focusChanged(let isActive):
            Text(isActive ? "Açık" : "Kapalı")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(isActive ? .notchIndigo : .white.opacity(0.65))
                .lineLimit(1)
                .truncationMode(.tail)

        case .muted(let isMuted):
            let vol = viewModel.volumeObserver.volume
            let isEffectiveMuted = isMuted || vol <= 0.005
            Text(isEffectiveMuted ? (Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Sessiz" : "Mute") : "%\(Int(round(vol * 100)))")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(isEffectiveMuted ? .notchRed : .white.opacity(0.90))
                .lineLimit(1)
                .truncationMode(.tail)

        case .volumeChange(let vol):
            let isEffectiveMuted = vol <= 0.005
            Text(isEffectiveMuted ? (Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Sessiz" : "Mute") : "%\(Int(round(vol * 100)))")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(isEffectiveMuted ? .notchRed : .white.opacity(0.90))
                .lineLimit(1)
                .truncationMode(.tail)

        case .brightnessChange(let b):
            Text("%\(Int(round(b * 100)))")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.90))
                .lineLimit(1)
                .truncationMode(.tail)
                .contentTransition(.numericText())

        case .keyboardBrightnessChange(let b):
            Text("%\(Int(round(b * 100)))")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.90))
                .lineLimit(1)
                .truncationMode(.tail)
                .contentTransition(.numericText())

        case .screenRecording(let startDate):
            if !isNotchContentVisible {
                screenRecordingElapsedView(from: startDate, at: Date())
            } else {
                TimelineView(.periodic(from: startDate, by: 1.0)) { context in
                    screenRecordingElapsedView(from: startDate, at: context.date)
                }
            }

        case .timer(let item):
            if item.isPaused || item.isExpired || !isNotchContentVisible {
                timerRightWingText(for: item, at: Date())
            } else {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    timerRightWingText(for: item, at: context.date)
                }
            }

        case .noInternet:
            Text(Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Çevrimdışı" : "Offline")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(Color(red: 0.98, green: 0.58, blue: 0.12))
                .lineLimit(1)
                .truncationMode(.tail)

        case .clipboard(let items):
            Text("\(items.count)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(Color(red: 0.35, green: 0.65, blue: 1.0))
                .lineLimit(1)
                .truncationMode(.tail)

        case .shelf:
            Text("\(ShelfManager.shared.items.count)")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(Color(red: 0.22, green: 0.62, blue: 1.0))
                .lineLimit(1)
                .truncationMode(.tail)

        case .externalDrive(let drives):
            if let drive = drives.first {
                if drives.count > 1 {
                    Text("\(drives.count) Sürücü")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundColor(drive.driveType.accentColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Text(drive.availableCapacityFormatted)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundColor(drive.driveType.accentColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

        case .externalDriveEjected:
            Text("Çıkarıldı")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(.notchGreen)
                .lineLimit(1)
                .truncationMode(.tail)

        case .calendarEvent(let event):
            Text(event.compactCountdownString)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(event.isHappeningNow ? .notchGreen : (event.conferencePlatform?.accentColor ?? event.calendarColor))
                .lineLimit(1)
                .truncationMode(.tail)

        case .calendarAlert(let event):
            Text(event.compactCountdownString)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(event.conferencePlatform?.accentColor ?? event.calendarColor)
                .lineLimit(1)
                .truncationMode(.tail)

        case .hotspot(let hotspot), .hotspotLowBattery(let hotspot):
            Text(hotspot.percentageFormatted)
                .font(.system(size: 12.0, weight: .bold, design: .rounded))
                .foregroundColor(hotspot.batteryColor)
                .lineLimit(1)
                .truncationMode(.tail)

        case .shortcutRunning:
            ShortcutCompactProgressRing(size: 16.5, lineWidth: 2.0)

        case .shortcutCompleted(let item):
            Text(item.phase == .failed ? "Hata" : "Tamam")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(item.phase == .failed ? .notchRed : .notchGreen)
                .lineLimit(1)
                .truncationMode(.tail)

        default:
            EmptyView()
        }
    }
}

    private func volumeIcon(for volume: Float, isMuted: Bool) -> String {
        if isMuted || volume <= 0.005 { return "speaker.slash.fill" }
        if volume < 0.33              { return "speaker.wave.1.fill" }
        if volume < 0.66              { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private func brightnessIcon(for brightness: Float) -> String {
        if brightness <= 0.01 {
            return "sun.min"
        } else if brightness < 0.50 {
            return "sun.min.fill"
        } else {
            return "sun.max.fill"
        }
    }

    @ViewBuilder
    private func timerLeftWingBadge(for item: TimerItem, at date: Date) -> some View {
        let rem = item.remaining(at: date)
        let isUrgent = rem <= 60.0
        let tintColor: Color = item.isExpired ? .notchRed : (isUrgent ? .notchRed : .notchOrange)
        ZStack {
            Circle()
                .fill(tintColor.opacity(0.20))
                .frame(width: 20, height: 20)

            Image(systemName: item.isPaused ? "pause.fill" : "timer")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(tintColor)
        }
    }

    @ViewBuilder
    private func screenRecordingElapsedView(from startDate: Date, at date: Date) -> some View {
        let elapsed = max(0, date.timeIntervalSince(startDate))
        let hours = Int(elapsed) / 3600
        let minutes = (Int(elapsed) % 3600) / 60
        let seconds = Int(elapsed) % 60
        let formatted = hours > 0
            ? String(format: "%02d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
        Text(formatted)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundColor(.notchRed)
            .lineLimit(1)
            .truncationMode(.tail)
            .offset(y: 2.0)
    }

    @ViewBuilder
    private func timerRightWingText(for item: TimerItem, at date: Date) -> some View {
        let rem = item.remaining(at: date)
        let isUrgent = rem <= 60.0
        let tintColor: Color = item.isExpired ? .notchRed : (isUrgent ? .notchRed : .notchOrange)
        Text(item.compactFormattedRemaining(at: date))
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundColor(tintColor)
            .lineLimit(1)
            .truncationMode(.tail)
            .opacity(item.isPaused ? 0.60 : 1.0)
            .offset(y: 2.0)
    }
}
