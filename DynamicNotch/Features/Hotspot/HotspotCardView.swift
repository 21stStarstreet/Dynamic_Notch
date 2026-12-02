// HotspotCardView.swift
// DynamicNotch / Features / Hotspot
//
// Apple-grade expanded interactive card for Personal Hotspot Live Activities.
// Features a framed Liquid Glass telemetry card, concentric battery gauge,
// cellular signal badge, and balanced Refresh + Network Settings action dock.

import SwiftUI
import AppKit

struct HotspotCardView: View {

    let hotspot: HotspotItem
    @ObservedObject private var manager = HotspotManager.shared

    @State private var refreshTrigger: Int = 0

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var activeHotspot: HotspotItem {
        if let live = manager.currentHotspot, live.isConnected {
            return live
        }
        if hotspot.isConnected {
            return hotspot
        }
        return .disconnected(currentWifiSSID: manager.currentWifiSSID)
    }

    private var accentColor: Color {
        if !activeHotspot.isConnected {
            return .white.opacity(0.50)
        }
        return activeHotspot.isLowBattery ? activeHotspot.batteryColor : .notchGreen
    }

    private var heroSubtitleText: String {
        if activeHotspot.isConnected {
            var parts: [String] = []
            if let uptime = activeHotspot.uptimeFormatted {
                parts.append(isTurkish ? "Bağlı • \(uptime)" : "Connected • \(uptime)")
            } else {
                parts.append(isTurkish ? "Wi-Fi Erişim Noktası" : "Wi-Fi Personal Hotspot")
            }
            if activeHotspot.isCharging {
                parts.append(isTurkish ? "Şarj oluyor" : "Charging")
            }
            return parts.joined(separator: " • ")
        }
        return activeHotspot.statusDescription
            ?? (isTurkish ? "Şu anda aktif erişim noktası yok" : "No active Personal Hotspot found")
    }

    var body: some View {
        VStack(spacing: 10) {

            // MARK: - Header Row (22pt)
            HStack(alignment: .center, spacing: 7) {
                Image(systemName: "personalhotspot")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(activeHotspot.isConnected ? Color.notchGreen : Color.white.opacity(0.48))

                Text(isTurkish ? "Kişisel Erişim Noktası" : "Personal Hotspot")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)

                Spacer(minLength: 8)

                statusHeaderBadge
            }
            .frame(height: 22)

            // MARK: - Hero Telemetry Card (56pt, inner concentric radius 12pt)
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    Circle()
                        .fill(activeHotspot.isConnected ? accentColor.opacity(0.15) : Color.white.opacity(0.08))
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    activeHotspot.isConnected ? accentColor.opacity(0.30) : Color.white.opacity(0.14),
                                    lineWidth: 0.5
                                )
                        )

                    Image(systemName: "personalhotspot")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(
                        activeHotspot.isConnected
                            ? activeHotspot.deviceName
                            : (isTurkish ? "Erişim Noktası Aktif Değil" : "No Active Hotspot")
                    )
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                    Text(heroSubtitleText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.56))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if activeHotspot.isConnected {
                    connectedTelemetryTrailing
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                    )
            )

            // MARK: - Action Dock (36pt Borderless Tinted Capsules)
            HStack(spacing: 10) {
                AppleTintedCapsuleCustomButton(
                    title: isTurkish ? "Yenile" : "Refresh",
                    role: .neutral,
                    size: .standard,
                    leadingIcon: {
                        refreshIconView
                    }
                ) {
                    refreshTrigger += 1
                    HotspotManager.shared.refreshHotspotState()
                }

                AppleTintedCapsuleButton(
                    title: isTurkish ? "Ağ Ayarları" : "Network Settings",
                    systemImage: "wifi",
                    role: activeHotspot.isConnected ? .success : .primary,
                    size: .standard
                ) {
                    openNetworkPreferences()
                }
            }
            .frame(height: 36)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 134)
    }

    // MARK: - Subviews

    @ViewBuilder
    private var refreshIconView: some View {
        Group {
            if #available(macOS 15.0, *) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10.5, weight: .semibold))
                    .symbolEffect(.rotate.clockwise, options: .nonRepeating, value: refreshTrigger)
            } else {
                Image(systemName: "arrow.2.circlepath")
                    .font(.system(size: 10.5, weight: .semibold))
                    .rotationEffect(.degrees(Double(refreshTrigger) * 360.0))
                    .animation(.easeInOut(duration: 0.42), value: refreshTrigger)
            }
        }
        .frame(width: 13, height: 13)
    }

    @ViewBuilder
    private var statusHeaderBadge: some View {
        if let cell = activeHotspot.cellularType, let bars = activeHotspot.signalBars {
            HStack(spacing: 5) {
                Text(cell)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))

                Image(systemName: "cellularbars", variableValue: Double(bars) / 4.0)
                    .font(.system(size: 9.0, weight: .semibold))
                    .foregroundStyle(Color.notchGreen)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                    )
            )
            .fixedSize()
        } else if activeHotspot.isConnected {
            HStack(spacing: 4.5) {
                Circle()
                    .fill(Color.notchGreen)
                    .frame(width: 5, height: 5)

                Text(isTurkish ? "Bağlı" : "Connected")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchGreen)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.notchGreen.opacity(0.14))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.notchGreen.opacity(0.28), lineWidth: 0.5)
                    )
            )
            .fixedSize()
        } else {
            HStack(spacing: 4.5) {
                Circle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 5, height: 5)

                Text(isTurkish ? "Bağlı Değil" : "Not Connected")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                    )
            )
            .fixedSize()
        }
    }

    @ViewBuilder
    private var connectedTelemetryTrailing: some View {
        if activeHotspot.batteryLevel != nil {
            VStack(alignment: .trailing, spacing: 2.5) {
                HStack(spacing: 6) {
                    batteryCapsuleGauge

                    Text(activeHotspot.percentageFormatted)
                        .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(activeHotspot.isLowBattery ? activeHotspot.batteryColor : .white)
                }

                if activeHotspot.isLowBattery {
                    Text(
                        activeHotspot.isCriticalBattery
                            ? (isTurkish ? "Kritik Pil" : "Critical Battery")
                            : (isTurkish ? "Düşük Pil" : "Low Battery")
                    )
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(activeHotspot.batteryColor)
                }
            }
            .fixedSize()
        } else {
            HStack(spacing: 4.5) {
                Image(systemName: "wifi")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.notchGreen)

                Text(isTurkish ? "Aktif" : "Active")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchGreen)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.notchGreen.opacity(0.14))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.notchGreen.opacity(0.28), lineWidth: 0.5)
                    )
            )
            .fixedSize()
        }
    }

    private var batteryCapsuleGauge: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 1.1)
                    .frame(width: 28, height: 14)

                RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                    .fill(activeHotspot.batteryColor)
                    .frame(width: max(3.0, 24.0 * CGFloat(activeHotspot.batteryFraction)), height: 10)
                    .padding(.leading, 2)

                if activeHotspot.isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 14)
                }
            }

            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color.white.opacity(0.32))
                .frame(width: 2, height: 5)
        }
    }

    private func openNetworkPreferences() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.network") {
            if !NSWorkspace.shared.open(url),
               let fallback = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") {
                NSWorkspace.shared.open(fallback)
            }
        }
    }
}
