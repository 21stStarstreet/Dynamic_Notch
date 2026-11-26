// BrightnessHUDView.swift
// DynamicNotch / Features / BrightnessHUD
//
// Apple-grade Display Brightness HUD:
// • Top row: Screen localized name (e.g. "Dahili Liquid Retina XDR Ekran" or "Ekran Parlaklığı")
// • Bottom row: Adaptive Sun icon (sun.min / sun.min.fill / sun.max.fill)
//   + Liquid Glass interactive scrubber bar + monospaced percentage level (0–100).

import SwiftUI
import AppKit

struct BrightnessHUDView: View {

    let brightness: Float
    var screenName: String = NSScreen.main?.localizedName ?? "Ekran Parlaklığı"
    var onSetBrightness: ((Float) -> Void)? = nil

    @State private var isDraggingBar: Bool = false
    @State private var isHoveringBar: Bool = false
    @State private var localScrubBrightness: Float? = nil
    @State private var hitEdgeHaptic: Bool = false

    private var effectiveBrightness: Float {
        min(max(localScrubBrightness ?? brightness, 0.0), 1.0)
    }

    private var numericLevel: Int {
        Int(round(effectiveBrightness * 100))
    }

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var displayScreenName: String {
        let trimmed = screenName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.lowercased().contains("built-in") {
            return isTurkish ? "Ekran Parlaklığı" : "Display Brightness"
        }
        return trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Top Row: Active Display Name
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(displayScreenName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.notchTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)
            }

            // Bottom Row: Sun Icon + Liquid Glass Scrubber Bar + Monospaced Numeric Level (0–100)
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: sunIcon)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 22, alignment: .leading)
                    .contentTransition(.symbolEffect(.replace))

                LiquidGlassTrackBar(
                    progressFraction: Double(effectiveBrightness),
                    tint: .white,
                    isHovering: isHoveringBar,
                    isDragging: isDraggingBar,
                    theme: .darkNotch,
                    metrics: .standard,
                    onDragChanged: { fraction in
                        if !isDraggingBar {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                isDraggingBar = true
                            }
                            NotchViewModel.shared?.beginControlInteraction()
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        }
                        if fraction <= 0.001 || fraction >= 0.999 {
                            if !hitEdgeHaptic {
                                hitEdgeHaptic = true
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            }
                        } else {
                            hitEdgeHaptic = false
                        }
                        let clamped = Float(fraction)
                        localScrubBrightness = clamped
                        onSetBrightness?(clamped)
                    },
                    onDragEnded: { fraction in
                        let clamped = Float(fraction)
                        onSetBrightness?(clamped)
                        localScrubBrightness = nil
                        hitEdgeHaptic = false
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            isDraggingBar = false
                        }
                        NotchViewModel.shared?.endControlInteraction()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    }
                )
                .frame(height: 18)
                .onHover { hovering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                        isHoveringBar = hovering
                    }
                    NotchViewModel.shared?.isHoveringSlider = hovering
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }

                Text("\(numericLevel)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(isDraggingBar ? 0.95 : (isHoveringBar ? 0.82 : 0.58)))
                    .frame(width: 28, alignment: .trailing)
                    .animation(.easeOut(duration: 0.16), value: isDraggingBar || isHoveringBar)
                    .contentTransition(.numericText())
            }
        }
        .onDisappear {
            if isDraggingBar {
                NotchViewModel.shared?.endControlInteraction()
            }
            isDraggingBar = false
            isHoveringBar = false
            localScrubBrightness = nil
            hitEdgeHaptic = false
            NotchViewModel.shared?.isHoveringSlider = false
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }

    private var sunIcon: String {
        if effectiveBrightness <= 0.01 {
            return "sun.min"
        } else if effectiveBrightness < 0.50 {
            return "sun.min.fill"
        } else {
            return "sun.max.fill"
        }
    }
}
