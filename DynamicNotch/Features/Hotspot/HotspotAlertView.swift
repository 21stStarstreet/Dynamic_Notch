// HotspotAlertView.swift
// DynamicNotch / Features / Hotspot
//
// Apple-grade transient Liquid Glass HUD displayed when a connected
// Personal Hotspot device's battery level drops to low or critical levels.

import SwiftUI

struct HotspotAlertView: View {

    let hotspot: HotspotItem
    var onDismiss: (() -> Void)? = nil

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
    @State private var isPulsing: Bool = false

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var warningTitle: String {
        if hotspot.isCriticalBattery {
            return isTurkish ? "Kritik Pil Uyarısı" : "Critical Hotspot Battery"
        }
        return isTurkish ? "Hotspot Pili Azalıyor" : "Hotspot Battery Low"
    }

    private var warningSubtitle: String {
        isTurkish
            ? "\(hotspot.deviceName) şarja takılmalı"
            : "Connect \(hotspot.deviceName) to power"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                Circle()
                    .fill(hotspot.batteryColor.opacity(0.16))
                    .overlay(
                        Circle()
                            .strokeBorder(hotspot.batteryColor.opacity(0.32), lineWidth: 0.5)
                    )

                Image(systemName: hotspot.batteryIconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(hotspot.batteryColor)
                    .opacity(isPulsing ? 0.72 : 1.0)
                    .animation(
                        isPulsing
                            ? .easeInOut(duration: 1.2).repeatForever(autoreverses: true)
                            : .default,
                        value: isPulsing
                    )
            }
            .frame(width: 36, height: 36)
            .onAppear {
                isPulsing = isNotchContentVisible
            }
            .onChange(of: isNotchContentVisible) { _, visible in
                isPulsing = visible
            }
            .onDisappear {
                isPulsing = false
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(warningTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(hotspot.batteryColor)
                        .lineLimit(1)

                    Text(hotspot.percentageFormatted)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(hotspot.batteryColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(hotspot.batteryColor.opacity(0.15))
                        )
                }

                Text(warningSubtitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                Circle()
                    .fill(Color.notchGreen.opacity(0.14))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.notchGreen.opacity(0.28), lineWidth: 0.5)
                    )

                Image(systemName: "personalhotspot")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.notchGreen)
            }
            .frame(width: 28, height: 28)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 38)
    }
}
