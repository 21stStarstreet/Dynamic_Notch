//
//  ConnectivityTileView.swift
//  DynamicNotch
//
//  Customizable Connectivity cluster tile and circular orb controls.
//

import SwiftUI
import AppKit

// MARK: - 3. Connectivity Cluster Widget (Customizable Controls up to colSpan × rowSpan)

struct ConnectivityClusterTileContent: View {
    let controls: [ConnectivityControlKind]
    @ObservedObject var networkObserver: NetworkObserver
    @ObservedObject var bluetoothObserver: BluetoothObserver
    @ObservedObject var focusObserver: FocusObserver
    @ObservedObject var volumeObserver: VolumeObserver
    @ObservedObject var timerObserver: TimerObserver
    @ObservedObject var clipboardObserver: ClipboardObserver
    @ObservedObject private var hotspotManager = HotspotManager.shared
    @ObservedObject private var externalDriveManager = ExternalDriveManager.shared
    @Environment(\.controlCenterUseBlackIconBackgrounds) private var useBlackIconBackgrounds

    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let viewModel: NotchViewModel

    private var hasBluetoothDevices: Bool {
        !bluetoothObserver.deviceBatteryPercentages.isEmpty
    }

    private let appleBlue = Color(red: 0.04, green: 0.52, blue: 1.00)
    private let appleGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
    private let appleIndigo = Color(red: 0.37, green: 0.36, blue: 0.90)

    private struct OrbDescriptor {
        let symbol: String
        let title: String
        let subtitle: String
        let isActive: Bool
        let color: Color
        let help: String
    }

    private func descriptor(for control: ConnectivityControlKind) -> OrbDescriptor {
        switch control {
        case .wifi:
            let active = networkObserver.isConnectedToWifi
            let sub = active ? (networkObserver.wifiSSID.isEmpty ? "Bağlı" : networkObserver.wifiSSID) : "Kapalı"
            return OrbDescriptor(
                symbol: active ? "wifi" : "wifi.slash",
                title: "Wi-Fi",
                subtitle: sub,
                isActive: active,
                color: appleBlue,
                help: networkObserver.wifiSSID.isEmpty ? "Wi-Fi Ayarları" : "Wi-Fi: \(networkObserver.wifiSSID)"
            )

        case .hotspot:
            let active = hotspotManager.isConnectedToHotspot
            let sub = active ? (hotspotManager.currentHotspot?.deviceName ?? "Bağlı") : "Hazır"
            return OrbDescriptor(
                symbol: "personalhotspot",
                title: "Hotspot",
                subtitle: sub,
                isActive: active,
                color: appleGreen,
                help: active ? "Hotspot: \(sub)" : "Hotspot & Ağ"
            )

        case .bluetooth:
            let sub = hasBluetoothDevices ? "\(bluetoothObserver.deviceBatteryPercentages.count) cihaz" : "Ayarlar"
            return OrbDescriptor(
                symbol: "dot.radiowaves.left.and.right",
                title: "Bluetooth",
                subtitle: sub,
                isActive: hasBluetoothDevices,
                color: appleBlue,
                help: hasBluetoothDevices ? "Bluetooth (\(sub))" : "Bluetooth Ayarları"
            )

        case .focus:
            let active = focusObserver.isFocusActive
            return OrbDescriptor(
                symbol: "moon.fill",
                title: "Odak",
                subtitle: active ? "Açık" : "Kapalı",
                isActive: active,
                color: appleIndigo,
                help: active ? "Odak Açık" : "Odak Modu"
            )

        case .vpn:
            let active = networkObserver.isVPNActive
            let sub = active ? (networkObserver.vpnTunnelName.isEmpty ? "Etkin" : networkObserver.vpnTunnelName) : "Kapalı"
            return OrbDescriptor(
                symbol: "lock.shield.fill",
                title: "VPN",
                subtitle: sub,
                isActive: active,
                color: appleIndigo,
                help: active ? "VPN Etkin (\(sub))" : "VPN Ayarları"
            )

        case .sound:
            let sub = volumeObserver.outputDeviceName.isEmpty ? "Çıkış Seç" : volumeObserver.outputDeviceName
            return OrbDescriptor(
                symbol: "airpodspro",
                title: control.title,
                subtitle: sub,
                isActive: false,
                color: control.accentColor,
                help: "Ses Çıkışı: \(sub)"
            )

        case .mute:
            let muted = volumeObserver.isMuted
            let symbol = muted ? "speaker.slash.fill" : "speaker.wave.2.fill"
            let pct = Int(round(volumeObserver.volume * 100))
            return OrbDescriptor(
                symbol: symbol,
                title: control.title,
                subtitle: muted ? "Sessizde" : "%\(pct)",
                isActive: muted,
                color: control.accentColor,
                help: muted ? "Sesi Aç" : "Sessize Al"
            )

        case .eject:
            let driveCount = externalDriveManager.mountedDrives.count
            let active = driveCount > 0
            return OrbDescriptor(
                symbol: "eject.fill",
                title: control.title,
                subtitle: active ? "\(driveCount) disk" : "Disk Yok",
                isActive: active,
                color: control.accentColor,
                help: active ? "Harici Diskler (\(driveCount))" : "Disk Çıkar"
            )

        case .timer:
            let active = timerObserver.activeTimer != nil
            return OrbDescriptor(
                symbol: "timer",
                title: control.title,
                subtitle: active ? "Etkin" : "Kur",
                isActive: active,
                color: control.accentColor,
                help: active ? "Aktif Zamanlayıcı" : "Zamanlayıcı Kur"
            )

        case .clipboard:
            let count = clipboardObserver.clipboardItems.count
            return OrbDescriptor(
                symbol: "doc.on.clipboard.fill",
                title: control.title,
                subtitle: count > 0 ? "\(count) öğe" : "Boş",
                isActive: count > 0,
                color: control.accentColor,
                help: count > 0 ? "Pano Geçmişi (\(count))" : "Pano Geçmişi"
            )

        default:
            return OrbDescriptor(
                symbol: control.systemImage,
                title: control.title,
                subtitle: control.correspondingModuleKind?.subtitle ?? control.title,
                isActive: false,
                color: control.accentColor,
                help: control.correspondingModuleKind?.subtitle ?? control.title
            )
        }
    }

    var body: some View {
        ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: appleBlue,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                isRecessedGroup: true
            )

            switch gridSize {
            case .w1h1:
                w1h1Orb
            case .w2h1:
                w2h1Cluster
            case .w3h1, .w4h1:
                horizontalOrbRow
            case .w2h2, .w3h2, .w4h2:
                matrixCluster
            default:
                matrixCluster
            }
        }
        .onAppear {
            viewModel.networkObserver.refreshSSIDIfNeeded()
        }
    }

    private var matrixCluster: some View {
        let displayControls = Array(controls.prefix(gridSize.connectivityClusterMaxItems))
        let hSpacing: CGFloat = gridSize == .w2h2 ? 8 : (gridSize == .w3h2 ? 12 : 14)
        let vSpacing: CGFloat = gridSize == .w2h2 ? 8 : 10
        let orbSize: CGFloat = 44

        return Group {
            if displayControls.count <= 2 {
                HStack(spacing: hSpacing) {
                    ForEach(displayControls) { control in
                        orbButton(for: control, size: orbSize)
                    }
                }
            } else {
                let topCount = min(gridSize.colSpan, (displayControls.count + 1) / 2)
                let topRow = Array(displayControls.prefix(topCount))
                let bottomRow = Array(displayControls.dropFirst(topCount))

                VStack(spacing: vSpacing) {
                    HStack(spacing: hSpacing) {
                        ForEach(topRow) { control in
                            orbButton(for: control, size: orbSize)
                        }
                    }

                    if !bottomRow.isEmpty {
                        HStack(spacing: hSpacing) {
                            ForEach(bottomRow) { control in
                                orbButton(for: control, size: orbSize)
                            }
                        }
                    }
                }
            }
        }
        .padding(10)
    }

    private var horizontalOrbRow: some View {
        let displayControls = Array(controls.prefix(gridSize.connectivityClusterMaxItems))
        let spacing: CGFloat = gridSize == .w4h1
            ? (displayControls.count >= 4 ? 14 : 16)
            : (displayControls.count >= 3 ? 12 : 16)
        let hPad: CGFloat = gridSize == .w4h1 ? 12 : 10

        return HStack(spacing: spacing) {
            ForEach(displayControls) { control in
                orbButton(for: control, size: 42)
            }
        }
        .padding(.horizontal, hPad)
    }

    @ViewBuilder
    private var w2h1Cluster: some View {
        let displayControls = Array(controls.prefix(gridSize.connectivityClusterMaxItems))
        if displayControls.count <= 1, let single = displayControls.first {
            let desc = descriptor(for: single)
            Button {
                ControlCenterManager.shared.executeConnectivityControl(single, viewModel: viewModel)
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(useBlackIconBackgrounds ? Color.black : (desc.isActive ? desc.color : Color.white.opacity(0.09)))
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        useBlackIconBackgrounds ? Color.white.opacity(0.16) : Color.clear,
                                        lineWidth: 0.5
                                    )
                            )
                            .frame(width: 34, height: 34)
                        Image(systemName: desc.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(desc.isActive ? .white : .white.opacity(0.68))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(desc.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(desc.subtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.52))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 11)
            }
            .buttonStyle(ControlTilePressStyle())
            .help(desc.help)
        } else {
            HStack(spacing: 12) {
                ForEach(displayControls) { control in
                    orbButton(for: control, size: 42)
                }
            }
            .padding(.horizontal, 10)
        }
    }

    private var w1h1Orb: some View {
        let control = controls.first ?? .wifi
        let desc = descriptor(for: control)
        return Button {
            ControlCenterManager.shared.executeConnectivityControl(control, viewModel: viewModel)
        } label: {
            ZStack {
                Circle()
                    .fill(useBlackIconBackgrounds ? Color.black : (desc.isActive ? desc.color : Color.clear))
                    .overlay(
                        Circle()
                            .strokeBorder(
                                useBlackIconBackgrounds ? Color.white.opacity(0.16) : Color.clear,
                                lineWidth: 0.5
                            )
                    )
                    .frame(width: 40, height: 40)
                Image(systemName: desc.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
        .buttonStyle(ControlTilePressStyle())
        .help(desc.help)
    }

    private func orbButton(for control: ConnectivityControlKind, size: CGFloat) -> some View {
        let desc = descriptor(for: control)
        return ConnectivityOrbButton(
            systemImage: desc.symbol,
            isActive: desc.isActive,
            activeColor: desc.color,
            size: size,
            help: desc.help
        ) {
            ControlCenterManager.shared.executeConnectivityControl(control, viewModel: viewModel)
        }
    }
}

struct ConnectivityOrbButton: View {
    let systemImage: String
    let isActive: Bool
    let activeColor: Color
    var size: CGFloat = 44
    let help: String
    let action: () -> Void

    @Environment(\.controlCenterUseBlackIconBackgrounds) private var useBlackIconBackgrounds
    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            ZStack {
                if useBlackIconBackgrounds {
                    Circle()
                        .fill(Color.black)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    Color.white.opacity(isActive ? 0.36 : (isHovered ? 0.22 : 0.12)),
                                    lineWidth: isActive ? 0.8 : 0.5
                                )
                        )
                        .frame(width: size, height: size)
                } else if isActive {
                    Circle()
                        .fill(activeColor)
                        .brightness(isHovered ? 0.06 : 0.0)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: size, height: size)
                } else {
                    Circle()
                        .fill(Color(red: 0.175, green: 0.175, blue: 0.19))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isHovered ? 0.14 : 0.08), lineWidth: 0.5)
                        )
                        .frame(width: size, height: size)
                }

                Image(systemName: systemImage)
                    .font(.system(size: size * 0.375, weight: .semibold))
                    .foregroundColor(
                        useBlackIconBackgrounds
                            ? (isActive ? .white : .white.opacity(isHovered ? 0.88 : 0.55))
                            : (isActive ? .white : .white.opacity(isHovered ? 0.92 : 0.72))
                    )
            }
        }
        .buttonStyle(ControlTilePressStyle())
        .help(help)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .onDisappear {
            isHovered = false
        }
    }
}
