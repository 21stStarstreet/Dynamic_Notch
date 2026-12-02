//
//  ControlCenterSliderPopupView.swift
//  DynamicNotch
//
//  In-place Liquid Glass popup card and shared popup backdrop/close chrome for 1x1 continuous sliders.
//

import SwiftUI
import AppKit

// MARK: - Shared Liquid Glass Popup Chrome

struct ControlCenterPopupBackdrop: View {
    let cornerRadius: CGFloat
    let accentColor: Color
    let size: CGSize
    var baseDarkOpacity: Double = 0.48
    var radialEndRadius: CGFloat = 240

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            shape
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)

            shape
                .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(baseDarkOpacity))

            shape
                .fill(
                    RadialGradient(
                        colors: [accentColor.opacity(0.18), .clear],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: radialEndRadius
                    )
                )

            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.16), location: 0.0),
                            .init(color: Color.white.opacity(0.02), location: 0.45),
                            .init(color: Color.white.opacity(0.06), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.46), location: 0.0),
                            .init(color: Color.white.opacity(0.14), location: 0.50),
                            .init(color: Color.white.opacity(0.24), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
    }
}

struct ControlCenterPopupCircleButton: View {
    var systemImage: String = "xmark"
    @Binding var isHovered: Bool
    var helpText: String? = nil
    let action: () -> Void

    var body: some View {
        let button = AppleTintedIconCircleButton(
            systemImage: systemImage,
            role: .neutral,
            diameter: 22,
            iconSize: 9,
            action: action
        )
        .onHover { hovering in
            isHovered = hovering
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            if isHovered {
                isHovered = false
            }
            LiquidGlassSliderCursor.resetIfPointingHand()
        }

        if let helpText {
            button.help(helpText)
        } else {
            button
        }
    }
}

// MARK: - In-Place Anchored Liquid Glass Popup for 1x1 Continuous Sliders

struct ControlCenterCompactSliderPopup: View {
    let kind: ControlModuleKind
    let viewModel: NotchViewModel
    let isExpanded: Bool
    let expandedSize: CGSize
    let currentSize: CGSize
    let cornerRadius: CGFloat
    let onDismiss: () -> Void

    var body: some View {
        switch kind {
        case .volumeSlider:
            CompactVolumePopupView(
                volumeObserver: viewModel.volumeObserver,
                viewModel: viewModel,
                isExpanded: isExpanded,
                expandedSize: expandedSize,
                currentSize: currentSize,
                cornerRadius: cornerRadius,
                onDismiss: onDismiss
            )
        case .brightnessSlider:
            CompactBrightnessPopupView(
                brightnessObserver: viewModel.brightnessObserver,
                viewModel: viewModel,
                isExpanded: isExpanded,
                expandedSize: expandedSize,
                currentSize: currentSize,
                cornerRadius: cornerRadius,
                onDismiss: onDismiss
            )
        case .keyboardBrightnessSlider:
            CompactKeyboardPopupView(
                kbObserver: viewModel.keyboardBrightnessObserver,
                viewModel: viewModel,
                isExpanded: isExpanded,
                expandedSize: expandedSize,
                currentSize: currentSize,
                cornerRadius: cornerRadius,
                onDismiss: onDismiss
            )
        default:
            EmptyView()
        }
    }
}

struct CompactVolumePopupView: View {
    @ObservedObject var volumeObserver: VolumeObserver
    let viewModel: NotchViewModel
    let isExpanded: Bool
    let expandedSize: CGSize
    let currentSize: CGSize
    let cornerRadius: CGFloat
    let onDismiss: () -> Void

    private var subtitleText: String {
        if volumeObserver.isMuted {
            return "Sessizde"
        }
        return volumeObserver.outputDeviceName.isEmpty ? "Mac Hoparlörleri" : volumeObserver.outputDeviceName
    }

    var body: some View {
        LiquidGlassSliderPopupCard(
            title: "Ses Düzeyi",
            subtitle: subtitleText,
            value: volumeObserver.isMuted ? 0.0 : volumeObserver.volume,
            iconProvider: { level in
                if level <= 0.01 {
                    return "speaker.slash.fill"
                } else if level < 0.34 {
                    return "speaker.wave.1.fill"
                } else if level < 0.67 {
                    return "speaker.wave.2.fill"
                } else {
                    return "speaker.wave.3.fill"
                }
            },
            accentColor: ControlModuleKind.volumeSlider.accentColor,
            isMuted: volumeObserver.isMuted,
            isExpanded: isExpanded,
            expandedSize: expandedSize,
            currentSize: currentSize,
            cornerRadius: cornerRadius,
            onIconTap: {
                viewModel.markControlCenterSliderInteraction(module: .volumeSlider)
                volumeObserver.toggleMute()
                viewModel.endControlCenterSliderInteraction(delay: 0.35)
            },
            onScrubChanged: { level in
                viewModel.markControlCenterSliderInteraction(module: .volumeSlider)
                volumeObserver.setVolume(level)
            },
            onScrubEnded: {
                viewModel.endControlCenterSliderInteraction(delay: 0.45)
            },
            onDismiss: onDismiss
        )
    }
}

struct CompactBrightnessPopupView: View {
    @ObservedObject var brightnessObserver: BrightnessObserver
    let viewModel: NotchViewModel
    let isExpanded: Bool
    let expandedSize: CGSize
    let currentSize: CGSize
    let cornerRadius: CGFloat
    let onDismiss: () -> Void

    private var displaySubtitle: String {
        ScreenHelper.cachedDisplayName
    }

    var body: some View {
        LiquidGlassSliderPopupCard(
            title: "Ekran Parlaklığı",
            subtitle: displaySubtitle,
            value: brightnessObserver.brightness,
            iconProvider: { level in
                if level <= 0.02 {
                    return "sun.min"
                } else if level < 0.45 {
                    return "sun.min.fill"
                } else {
                    return "sun.max.fill"
                }
            },
            accentColor: ControlModuleKind.brightnessSlider.accentColor,
            isExpanded: isExpanded,
            expandedSize: expandedSize,
            currentSize: currentSize,
            cornerRadius: cornerRadius,
            onScrubChanged: { level in
                viewModel.markControlCenterSliderInteraction(module: .brightnessSlider)
                brightnessObserver.setBrightness(level)
            },
            onScrubEnded: {
                viewModel.endControlCenterSliderInteraction(delay: 0.45)
            },
            onDismiss: onDismiss
        )
    }
}

struct CompactKeyboardPopupView: View {
    @ObservedObject var kbObserver: KeyboardBrightnessObserver
    let viewModel: NotchViewModel
    let isExpanded: Bool
    let expandedSize: CGSize
    let currentSize: CGSize
    let cornerRadius: CGFloat
    let onDismiss: () -> Void

    var body: some View {
        LiquidGlassSliderPopupCard(
            title: "Klavye Işığı",
            subtitle: "Klavye Aydınlatması",
            value: kbObserver.brightness,
            iconProvider: { level in
                level < 0.45 ? "light.min" : "light.max"
            },
            accentColor: ControlModuleKind.keyboardBrightnessSlider.accentColor,
            isExpanded: isExpanded,
            expandedSize: expandedSize,
            currentSize: currentSize,
            cornerRadius: cornerRadius,
            onScrubChanged: { level in
                viewModel.markControlCenterSliderInteraction(module: .keyboardBrightnessSlider)
                kbObserver.setBrightness(level)
            },
            onScrubEnded: {
                viewModel.endControlCenterSliderInteraction(delay: 0.45)
            },
            onDismiss: onDismiss
        )
    }
}

struct LiquidGlassSliderPopupCard: View {
    let title: String
    let subtitle: String
    let value: Float
    let iconProvider: (Float) -> String
    let accentColor: Color
    var isMuted: Bool = false
    let isExpanded: Bool
    let expandedSize: CGSize
    let currentSize: CGSize
    let cornerRadius: CGFloat
    var onIconTap: (() -> Void)? = nil
    let onScrubChanged: (Float) -> Void
    let onScrubEnded: () -> Void
    let onDismiss: () -> Void

    @State private var isHoveringSlider: Bool = false
    @State private var isDraggingSlider: Bool = false
    @State private var localScrubValue: Float? = nil
    @State private var hitEdgeHaptic: Bool = false
    @State private var isHoveringIcon: Bool = false
    @State private var isHoveringClose: Bool = false

    private var effectiveValue: Float {
        max(0.0, min(1.0, localScrubValue ?? value))
    }

    private var isEffectivelyMuted: Bool {
        (localScrubValue == nil && isMuted) || (isMuted && effectiveValue <= 0.005)
    }

    private var activeTint: Color {
        isEffectivelyMuted ? .notchRed : accentColor
    }

    private var percentageText: String {
        "%\(Int(round(effectiveValue * 100)))"
    }

    private var readoutColor: Color {
        if isEffectivelyMuted {
            return .notchRed
        }
        return Color.white.opacity(isDraggingSlider ? 0.96 : (isHoveringSlider ? 0.86 : 0.68))
    }

    private var currentIcon: String {
        iconProvider(effectiveValue)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            // Morphing Liquid Glass Shell
            ControlCenterPopupBackdrop(
                cornerRadius: cornerRadius,
                accentColor: activeTint,
                size: currentSize,
                baseDarkOpacity: 0.45,
                radialEndRadius: 190
            )

            // Collapsed 1x1 Origin Icon (Seamless handoff at morph start/end)
            Image(systemName: currentIcon)
                .font(.system(size: 16.5, weight: .semibold))
                .foregroundColor(activeTint)
                .scaleEffect(isExpanded ? 1.3 : 1.0)
                .opacity(isExpanded ? 0.0 : 0.92)
                .allowsHitTesting(false)

            // Expanded Slider Interior (Fixed natural frame so text/bar never squash during morph)
            VStack(alignment: .leading, spacing: 11) {
                // Top Row: Adaptive Icon + Title/Subtitle + Percentage + Close
                HStack(spacing: 9) {
                    badgeIconView

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(subtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer(minLength: 4)

                    Text(percentageText)
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                        .foregroundColor(readoutColor)
                        .animation(.easeOut(duration: 0.16), value: isDraggingSlider || isHoveringSlider)
                        .contentTransition(.numericText())

                    ControlCenterPopupCircleButton(isHovered: $isHoveringClose, action: onDismiss)
                }

                // Bottom Row: Unified Liquid Glass Scrubber Bar
                LiquidGlassTrackBar(
                    progressFraction: Double(effectiveValue),
                    tint: activeTint,
                    isHovering: isHoveringSlider,
                    isDragging: isDraggingSlider,
                    axis: .horizontal,
                    theme: .darkCard,
                    metrics: .standard,
                    troughColorOverride: isEffectivelyMuted ? Color.notchRed.opacity(0.22) : nil,
                    isInteractive: true,
                    useHighPriorityDrag: true,
                    onDragChanged: { fraction in
                        if !isDraggingSlider {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                isDraggingSlider = true
                            }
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
                        localScrubValue = clamped
                        onScrubChanged(clamped)
                    },
                    onDragEnded: { fraction in
                        let clamped = Float(fraction)
                        onScrubChanged(clamped)
                        localScrubValue = nil
                        hitEdgeHaptic = false
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            isDraggingSlider = false
                        }
                        onScrubEnded()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    }
                )
                .frame(height: 20)
                .onHover { hovering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                        isHoveringSlider = hovering
                    }
                    NotchViewModel.shared?.isHoveringSlider = hovering
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: expandedSize.width, height: expandedSize.height)
            .scaleEffect(isExpanded ? 1.0 : 0.72)
            .opacity(isExpanded ? 1.0 : 0.0)
            .allowsHitTesting(isExpanded)
        }
        .frame(width: currentSize.width, height: currentSize.height)
        .clipShape(shape)
        .shadow(
            color: Color.black.opacity(isExpanded ? 0.55 : 0.25),
            radius: isExpanded ? 18 : 6,
            x: 0,
            y: isExpanded ? 8 : 3
        )
        .onDisappear {
            let wasDragging = isDraggingSlider
            localScrubValue = nil
            hitEdgeHaptic = false
            isHoveringSlider = false
            isDraggingSlider = false
            isHoveringIcon = false
            isHoveringClose = false
            NotchViewModel.shared?.isHoveringSlider = false
            LiquidGlassSliderCursor.resetIfPointingHand()
            if wasDragging {
                onScrubEnded()
            }
        }
    }

    @ViewBuilder
    private var badgeIconView: some View {
        let iconCircle = ZStack {
            Circle()
                .fill(activeTint.opacity(isHoveringIcon ? 0.28 : 0.18))
                .frame(width: 28, height: 28)

            Image(systemName: currentIcon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(activeTint)
                .contentTransition(.symbolEffect(.replace))
        }
        .scaleEffect((onIconTap != nil && isHoveringIcon) ? 1.07 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHoveringIcon)

        if let onIconTap {
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onIconTap()
            } label: {
                iconCircle
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHoveringIcon = hovering
                LiquidGlassSliderCursor.setPointingHand(hovering)
            }
        } else {
            iconCircle
        }
    }
}
