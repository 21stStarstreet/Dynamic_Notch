// ShortcutExecutionViews.swift
// DynamicNotch / Features / Shortcuts

import SwiftUI
import AppKit

// MARK: - Shortcuts Dynamic Island Live Activity & Completion HUD

struct ShortcutCompactProgressRing: View {
    var size: CGFloat = 16.5
    var lineWidth: CGFloat = 2.0
    var accentColor: Color = Color(red: 0.42, green: 0.36, blue: 0.96)

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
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
                .animation(
                    isSpinning ? .linear(duration: 0.95).repeatForever(autoreverses: false) : .default,
                    value: isSpinning
                )
        }
        .onAppear {
            isSpinning = isNotchContentVisible
        }
        .onChange(of: isNotchContentVisible) { _, visible in
            isSpinning = visible
        }
        .onDisappear {
            isSpinning = false
        }
    }
}

struct ShortcutExecutionLiveActivityView: View {
    let item: ShortcutExecutionItem
    let onStop: () -> Void

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible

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

                if !isNotchContentVisible {
                    shortcutElapsedText(at: Date())
                } else {
                    TimelineView(.periodic(from: item.startedAt, by: 1.0)) { context in
                        shortcutElapsedText(at: context.date)
                    }
                }
            }

            Spacer(minLength: 8)

            AppleTintedCapsuleButton(
                title: "Durdur",
                role: .destructive,
                size: .compact,
                fillsWidth: false,
                action: onStop
            )
        }
        .frame(height: 52)
    }

    private func shortcutElapsedText(at date: Date) -> some View {
        let elapsed = max(0, Int(date.timeIntervalSince(item.startedAt)))
        let formatted = String(format: "%d:%02d", elapsed / 60, elapsed % 60)
        return Text("Çalıştırılıyor · \(formatted)")
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundColor(subtitleLavender)
            .lineLimit(1)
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

                AppleTintedIconCircleButton(
                    systemImage: "xmark",
                    role: .neutral,
                    diameter: 24,
                    iconSize: 9,
                    action: onDismiss
                )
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
                        AppleTintedCapsuleButton(
                            title: "Aç",
                            systemImage: "arrow.up.forward",
                            role: .custom(subtitleLavender),
                            size: .micro,
                            fillsWidth: false
                        ) {
                            NSWorkspace.shared.open(url)
                            onDismiss()
                        }
                    }

                    AppleTintedCapsuleButton(
                        title: didCopyOutput ? "Kopyalandı" : "Kopyala",
                        systemImage: didCopyOutput ? "checkmark" : "doc.on.doc",
                        role: didCopyOutput ? .success : .neutral,
                        size: .micro,
                        fillsWidth: false
                    ) {
                        copyOutput(output)
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 3)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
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
