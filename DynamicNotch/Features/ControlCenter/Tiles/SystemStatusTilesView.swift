//
//  SystemStatusTilesView.swift
//  DynamicNotch
//
//  Battery, Focus, Mute, Sound & AirPods route, Timer, Mic Mute, Shelf, and Eject tiles.
//

import SwiftUI
import AppKit

// MARK: - 4. Live Status & Utility Tiles

struct BatteryTileContent: View {
    @ObservedObject var batteryObserver: BatteryObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        Button {
            onExecute()
        } label: {
            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: batteryObserver.isCharging ? .notchGreen : (batteryObserver.percentage <= 20 ? .notchRed : .notchGreen),
                    isActive: batteryObserver.isCharging,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                if gridSize == .w1h1 {
                    ZStack(alignment: .topTrailing) {
                        CircularBatteryView(percentage: batteryObserver.percentage, size: 38, lineWidth: 3.2)
                        if batteryObserver.isCharging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundColor(.notchGreen)
                                .padding(2.5)
                                .background(Circle().fill(Color.black.opacity(0.75)))
                                .offset(x: 3, y: -2)
                        }
                    }
                } else if gridSize == .w2h2 || gridSize == .w3h2 {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            CircularBatteryView(percentage: batteryObserver.percentage, size: 46, lineWidth: 3.6)
                            Spacer()
                            if batteryObserver.isCharging {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.notchGreen)
                                    .padding(6)
                                    .background(Circle().fill(Color.notchGreen.opacity(0.16)))
                            }
                        }
                        Spacer(minLength: 6)
                        Text("%\(batteryObserver.percentage)")
                            .font(.system(size: 15, weight: .bold))
                            .monospacedDigit()
                            .foregroundColor(.white)
                        Text(batteryObserver.isCharging ? "Şarj Oluyor" : "Pil Gücü")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.56))
                            .lineLimit(1)
                    }
                    .padding(12)
                } else {
                    HStack(spacing: 9) {
                        CircularBatteryView(percentage: batteryObserver.percentage, size: 32, lineWidth: 3.0)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("%\(batteryObserver.percentage)")
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundColor(.white)
                            Text(batteryObserver.isCharging ? "Şarj Oluyor" : "Pil Gücü")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.54))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                }
            }
        }
        .buttonStyle(ControlTilePressStyle())
    }
}

struct FocusTileContent: View {
    @ObservedObject var focusObserver: FocusObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .focus,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: focusObserver.isFocusActive,
            activeSubtitle: focusObserver.isFocusActive ? "Açık" : "Kapalı",
            iconOverride: focusObserver.isFocusActive ? "moon.fill" : "moon",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

struct MuteTileContent: View {
    @ObservedObject var volumeObserver: VolumeObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .mute,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: volumeObserver.isMuted,
            activeSubtitle: volumeObserver.isMuted ? "Sessiz" : "Ses Açık",
            iconOverride: volumeObserver.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}
// MARK: - Sound & AirPods Output Route Tile

struct SoundTileContent: View {
    @ObservedObject var volumeObserver: VolumeObserver
    @ObservedObject var bluetoothObserver: BluetoothObserver
    @ObservedObject private var audioManager = AudioDeviceManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var activeDeviceName: String {
        audioManager.currentDefaultDevice?.name ?? volumeObserver.outputDeviceName
    }

    private func compactBatteryBadge(for device: AudioDeviceItem) -> String? {
        guard device.transportType == .bluetooth else { return nil }
        let ap = bluetoothObserver.airPodsBattery(for: device.name)
        if ap.hasAnyData {
            if let l = ap.left, let r = ap.right {
                return "%\((l + r) / 2)"
            }
            if let val = ap.left ?? ap.right ?? ap.caseLevel {
                return "%\(val)"
            }
        }
        if let pct = bluetoothObserver.batteryPercentage(for: device.name) {
            return "%\(pct)"
        }
        return nil
    }

    private func detailedBatteryText(for device: AudioDeviceItem) -> String? {
        guard device.transportType == .bluetooth else { return nil }
        let ap = bluetoothObserver.airPodsBattery(for: device.name)
        if ap.hasAnyData {
            let parts = [
                ap.left.map { "S:%\($0)" },
                ap.right.map { "Sğ:%\($0)" },
                ap.caseLevel.map { "K:%\($0)" }
            ].compactMap { $0 }
            if !parts.isEmpty {
                return parts.joined(separator: " · ")
            }
        }
        if let pct = bluetoothObserver.batteryPercentage(for: device.name) {
            return "Pil %\(pct)"
        }
        return nil
    }

    private var compactSubtitle: String {
        if let active = audioManager.currentDefaultDevice, let badge = compactBatteryBadge(for: active) {
            return "\(active.name) · \(badge)"
        }
        return activeDeviceName
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .sound,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                activeSubtitle: compactSubtitle,
                iconOverride: audioManager.currentDefaultDevice?.sfSymbol,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            let maxDevices = gridSize == .w4h1 ? 3 : 2
            let devices = Array(audioManager.outputDevices.prefix(maxDevices))
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: audioManager.currentDefaultDevice?.sfSymbol ?? "airpodspro",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Ses Çıkış Aygıtları",
                onExecute: onExecute
            ) {
                if devices.isEmpty {
                    AppleControlToggleButton(
                        title: "Çıkış Seç",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 12,
                        action: onExecute
                    )
                } else {
                    HStack(spacing: gridSize == .w4h1 ? 6 : 5) {
                        ForEach(devices) { device in
                            SoundOutputCapsuleButton(
                                device: device,
                                batteryText: compactBatteryBadge(for: device),
                                isCapsule: true
                            ) {
                                if !isEditMode {
                                    audioManager.setDefaultOutputDevice(device)
                                }
                            }
                        }
                    }
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let isFourWide = (gridSize == .w4h2)
            let devices = Array(audioManager.outputDevices.prefix(isFourWide ? 4 : 2))
            let activeBattery = audioManager.currentDefaultDevice.flatMap { detailedBatteryText(for: $0) }

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.sound.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: audioManager.currentDefaultDevice?.sfSymbol ?? "airpodspro",
                        title: isCompact ? "Ses Çıkışı" : activeDeviceName,
                        subtitle: activeBattery ?? (isCompact ? nil : "Ses Çıkışı"),
                        isCompactWidth: isCompact,
                        helpText: "Ses Çıkışı Seçiciyi Aç",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if devices.isEmpty {
                        AppleControlToggleButton(
                            icon: "speaker.wave.2.fill",
                            title: "Çıkış Seç",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    } else if isFourWide && devices.count > 2 {
                        let firstRowCount = Int(ceil(Double(devices.count) / 2.0))
                        let top = Array(devices.prefix(firstRowCount))
                        let bottom = Array(devices.dropFirst(firstRowCount))
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(top) { device in
                                    SoundOutputCapsuleButton(
                                        device: device,
                                        batteryText: compactBatteryBadge(for: device),
                                        isCapsule: false
                                    ) {
                                        if !isEditMode {
                                            audioManager.setDefaultOutputDevice(device)
                                        }
                                    }
                                }
                            }
                            HStack(spacing: 6) {
                                ForEach(bottom) { device in
                                    SoundOutputCapsuleButton(
                                        device: device,
                                        batteryText: compactBatteryBadge(for: device),
                                        isCapsule: false
                                    ) {
                                        if !isEditMode {
                                            audioManager.setDefaultOutputDevice(device)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(devices) { device in
                                SoundOutputCapsuleButton(
                                    device: device,
                                    batteryText: compactBatteryBadge(for: device),
                                    isCapsule: false
                                ) {
                                    if !isEditMode {
                                        audioManager.setDefaultOutputDevice(device)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

struct SoundOutputCapsuleButton: View {
    let device: AudioDeviceItem
    let batteryText: String?
    let isCapsule: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let isActive = device.isCurrentDefault
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: device.sfSymbol)
                    .font(.system(size: 11, weight: isActive ? .bold : .semibold))

                Text(device.name)
                    .font(.system(size: 11, weight: isActive ? .bold : .medium))
                    .lineLimit(1)

                if !isCapsule {
                    Spacer(minLength: 2)
                }

                if let batteryText {
                    Text(batteryText)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .opacity(isActive ? 0.72 : 0.65)
                } else if isActive && !isCapsule {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                }
            }
            .foregroundColor(
                isActive
                    ? Color.black.opacity(0.88)
                    : Color.white.opacity(isHovered ? 0.96 : 0.76)
            )
            .padding(.horizontal, isCapsule ? 8 : 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                Group {
                    if isCapsule {
                        if isActive {
                            Capsule(style: .continuous).fill(Color(white: isHovered ? 1.0 : 0.96))
                        } else {
                            AppleSpaceHairlineSurface(shape: Capsule(style: .continuous), isHovered: isHovered)
                        }
                    } else {
                        if isActive {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: isHovered ? 1.0 : 0.96))
                        } else {
                            AppleSpaceHairlineSurface(shape: RoundedRectangle(cornerRadius: 10, style: .continuous), isHovered: isHovered)
                        }
                    }
                }
            )
        }
        .buttonStyle(ControlTilePressStyle())
        .help(device.name)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

struct TimerTileContent: View {
    @ObservedObject var timerObserver: TimerObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        if let active = timerObserver.activeTimer, !active.isExpired {
            StandardSymbolTileScaffold(
                kind: .timer,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: true,
                liveTimer: active,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )
        } else {
            StandardSymbolTileScaffold(
                kind: .timer,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                activeSubtitle: "Zamanlayıcı Kur",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )
        }
    }
}
// MARK: - Mic Mute Tile

struct MicMuteTileContent: View {
    @ObservedObject private var audioManager = AudioDeviceManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .micMute,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: audioManager.isInputMuted,
            activeBadgeText: audioManager.isInputMuted ? "Sessizde" : "Açık",
            activeSubtitle: audioManager.isInputMuted
                ? "Mikrofon Sessizde"
                : (audioManager.currentDefaultInputDevice?.name ?? "Mikrofon Açık"),
            iconOverride: audioManager.isInputMuted ? "mic.slash.fill" : "mic.fill",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}
struct ShelfTileContent: View {
    @ObservedObject private var shelfManager = ShelfManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var count: Int { shelfManager.items.count }

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .shelf,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: count > 0,
            countBadge: count > 0 ? count : nil,
            activeSubtitle: shelfManager.items.first?.name ?? "Dosya Bırak",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

struct EjectTileContent: View {
    @ObservedObject private var driveManager = ExternalDriveManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var count: Int { driveManager.mountedDrives.count }

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .eject,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: count > 0,
            countBadge: count > 0 ? count : nil,
            activeSubtitle: driveManager.mountedDrives.first?.name ?? "Bağlı Disk Yok",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}
