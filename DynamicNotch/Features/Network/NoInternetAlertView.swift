// NoInternetAlertView.swift
// DynamicNotch / Features / Network
//
// Apple-grade Interactive System Dialog for internet connectivity loss.
// Balanced two-row Liquid Glass layout (status header + concentric action buttons)
// sized symmetrically for both Physical Notch and Floating Island presentations.

import SwiftUI
import AppKit

struct NoInternetAlertView: View {

    let onDismiss: () -> Void
    let onSettings: () -> Void

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
    @State private var isPulsing: Bool = false

    private let warningAmber = Color(red: 0.98, green: 0.62, blue: 0.16)

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var titleText: String {
        isTurkish ? "İnternet Bağlantısı Yok" : "No Internet Connection"
    }

    private var subtitleText: String {
        isTurkish
            ? "Wi-Fi veya Ethernet bağlantısı kesildi."
            : "Wi-Fi or Ethernet connection was lost."
    }

    private var statusText: String {
        isTurkish ? "Çevrimdışı" : "Offline"
    }

    private var okText: String {
        isTurkish ? "Tamam" : "OK"
    }

    private var settingsText: String {
        isTurkish ? "Ağ Ayarları" : "Network Settings"
    }

    var body: some View {
        VStack(spacing: 12) {

            // MARK: - Top Row: Amber Glass Icon + Clear Copy + Offline Status Pill (40pt)
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    Circle()
                        .fill(warningAmber.opacity(0.16))
                        .overlay(
                            Circle()
                                .strokeBorder(warningAmber.opacity(0.32), lineWidth: 0.5)
                        )

                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(warningAmber)
                        .opacity(isPulsing ? 0.72 : 1.0)
                        .animation(
                            isPulsing
                                ? .easeInOut(duration: 1.25).repeatForever(autoreverses: true)
                                : .default,
                            value: isPulsing
                        )
                }
                .frame(width: 38, height: 38)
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
                    Text(titleText)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(subtitleText)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.white.opacity(0.58))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4.5) {
                    Circle()
                        .fill(warningAmber)
                        .frame(width: 5, height: 5)
                        .opacity(isPulsing ? 0.55 : 1.0)

                    Text(statusText)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(warningAmber)
                        .lineLimit(1)
                }
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(warningAmber.opacity(0.13))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(warningAmber.opacity(0.28), lineWidth: 0.5)
                        )
                )
                .fixedSize()
            }
            .frame(height: 40)

            // MARK: - Bottom Row: Borderless Tinted Capsule Action Buttons (36pt)
            HStack(spacing: 10) {
                AppleTintedCapsuleButton(
                    title: okText,
                    role: .neutral,
                    size: .standard
                ) {
                    onDismiss()
                }

                AppleTintedCapsuleButton(
                    title: settingsText,
                    systemImage: "wifi",
                    role: .primary,
                    size: .standard
                ) {
                    onSettings()
                }
            }
            .frame(height: 36)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 88)
    }
}
