// KeyboardBrightnessHUDView.swift
// DynamicNotch / Features / KeyboardHUD
//
// Apple-grade Keyboard Backlight HUD:
// • Top row: Localized header ("Klavye Aydınlatması" / "Keyboard Brightness")
// • Bottom row: Dynamic Keyboard icon (keyboard / keyboard.fill)
//   + Liquid Glass interactive scrubber bar + monospaced percentage level (0–100).
//
// Built to the exact visual, typographic, and physical standards of VolumeHUDView and BrightnessHUDView.

import SwiftUI
import AppKit

struct KeyboardBrightnessHUDView: View {

    let brightness: Float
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

    private var headerTitle: String {
        isTurkish ? "Klavye Aydınlatması" : "Keyboard Brightness"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Top Row: Localized Header Title
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(headerTitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.notchTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)
            }

            // Bottom Row: Keyboard Icon + Liquid Glass Scrubber Bar + Monospaced Numeric Level (0–100)
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: keyboardIcon)
                    .font(.system(size: 14.5, weight: .semibold))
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

    private var keyboardIcon: String {
        effectiveBrightness <= 0.01 ? "keyboard" : "keyboard.fill"
    }
}
