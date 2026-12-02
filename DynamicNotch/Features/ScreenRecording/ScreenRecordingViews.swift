// ScreenRecordingViews.swift
// DynamicNotch / Features / ScreenRecording

import SwiftUI
import AppKit

// MARK: - Screen Recording Views (Live Activity & Compact Wing)

struct ScreenRecordingWingDot: View {
    var size: CGFloat = 8.0
    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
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
        .animation(
            isPulsing ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .default,
            value: isPulsing
        )
        .onAppear {
            isPulsing = isNotchContentVisible
        }
        .onChange(of: isNotchContentVisible) { _, visible in
            isPulsing = visible
        }
        .onDisappear {
            isPulsing = false
        }
    }
}

struct ScreenRecordingLiveActivityView: View {
    let startDate: Date
    let onStop: () -> Void

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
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
            .animation(
                pulse ? .easeInOut(duration: 0.85).repeatForever(autoreverses: true) : .default,
                value: pulse
            )
            .onAppear { pulse = isNotchContentVisible }
            .onChange(of: isNotchContentVisible) { _, visible in
                pulse = visible
            }
            .onDisappear { pulse = false }

            // Title & Live Elapsed Duration
            VStack(alignment: .leading, spacing: 2) {
                Text("Ekran Kaydediliyor")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                if !isNotchContentVisible {
                    elapsedDurationText(at: Date())
                } else {
                    TimelineView(.periodic(from: startDate, by: 1.0)) { context in
                        elapsedDurationText(at: context.date)
                    }
                }
            }

            Spacer(minLength: 8)

            // Tactile Stop Button
            AppleTintedCapsuleButton(
                title: "Durdur",
                systemImage: "stop.fill",
                role: .destructive,
                size: .compact,
                fillsWidth: false,
                action: onStop
            )
        }
    }

    private func elapsedDurationText(at date: Date) -> some View {
        let elapsed = max(0, date.timeIntervalSince(startDate))
        let hours = Int(elapsed) / 3600
        let minutes = (Int(elapsed) % 3600) / 60
        let seconds = Int(elapsed) % 60
        let formatted = hours > 0
            ? String(format: "%02d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
        return Text(formatted)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundColor(Color(red: 1.0, green: 0.35, blue: 0.30))
            .lineLimit(1)
    }
}
