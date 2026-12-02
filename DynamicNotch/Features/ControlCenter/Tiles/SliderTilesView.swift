//
//  SliderTilesView.swift
//  DynamicNotch
//
//  Liquid Glass continuous sliders and 1x1 compact ring badges (volume, display, keyboard brightness).
//

import SwiftUI
import AppKit

// MARK: - 1. Unified Apple Liquid Glass Interactive Slider Engine

struct LiquidGlassSliderScaffold: View {
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let title: String
    let subtitle: String
    let value: Float
    let iconProvider: (Float) -> String
    let accentColor: Color
    var isDimmed: Bool = false
    let isEditMode: Bool
    let isHovered: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    var onIconTap: (() -> Void)? = nil
    let onScrubChanged: (Float) -> Void
    let onScrubEnded: () -> Void
    let onDragStateChanged: (Bool) -> Void

    @State private var isScrubbing: Bool = false
    @State private var isHoveringTrack: Bool = false
    @State private var isHoveringIcon: Bool = false
    @State private var localScrubValue: Float? = nil
    @State private var hitEdgeHaptic: Bool = false

    private var effectiveValue: Float {
        max(0.0, min(1.0, localScrubValue ?? value))
    }

    private var isEffectivelyDimmed: Bool {
        (localScrubValue == nil && isDimmed) || (isDimmed && effectiveValue <= 0.005)
    }

    private var activeTint: Color {
        isEffectivelyDimmed ? .notchRed : accentColor
    }

    private var troughOverride: Color? {
        isEffectivelyDimmed ? Color.notchRed.opacity(0.22) : nil
    }

    private var tileShape: LiquidGlassTileShape {
        LiquidGlassTileShape(gridSize: gridSize, cellSize: cellSize)
    }

    private var percentageText: String {
        "%\(Int(round(effectiveValue * 100)))"
    }

    private var readoutColor: Color {
        if isEffectivelyDimmed {
            return .notchRed
        }
        return Color.white.opacity(isScrubbing ? 0.96 : ((isHoveringTrack || isHovered) ? 0.84 : 0.58))
    }

    private var currentIcon: String {
        iconProvider(effectiveValue)
    }

    var body: some View {
        ZStack {
            // Apple Dark Mode Platter Surface
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: activeTint,
                isActive: false,
                isHovered: isHovered || isScrubbing,
                isPressed: false,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            sliderTileBody
                .clipShape(tileShape)
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .onChange(of: isEditMode) { _, edit in
            if edit {
                resetInteractionState()
            }
        }
        .onDisappear {
            resetInteractionState()
        }
    }

    @ViewBuilder
    private var sliderTileBody: some View {
        switch gridSize {
        case .w1h2:
            VStack(spacing: 5) {
                Text(percentageText)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(readoutColor)
                    .frame(height: 13)
                    .animation(.easeOut(duration: 0.16), value: isScrubbing || isHoveringTrack)
                    .contentTransition(.numericText())

                sliderTrack(axis: .vertical, metrics: .compact)
                    .frame(width: 22)
                    .frame(maxHeight: .infinity)

                sliderIconView(size: 13.5, badgeDiameter: nil)
                    .frame(width: 22, height: 18)
            }
            .padding(.vertical, 10)
            .frame(width: tileSize.width, height: tileSize.height)

        case .w2h1:
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    sliderIconView(size: 11.0, badgeDiameter: nil)

                    Spacer(minLength: 4)

                    Text(percentageText)
                        .font(.system(size: 10.0, weight: .semibold, design: .monospaced))
                        .foregroundColor(readoutColor)
                        .animation(.easeOut(duration: 0.16), value: isScrubbing || isHoveringTrack)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 16)

                sliderTrack(axis: .horizontal, metrics: .compact)
                    .frame(height: 18)
                    .padding(.horizontal, 14)
            }
            .frame(width: tileSize.width, height: tileSize.height, alignment: .center)

        case .w3h1, .w4h1:
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    sliderIconView(size: 11.5, badgeDiameter: nil)

                    Text(title)
                        .font(.system(size: 11.0, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Text(percentageText)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(readoutColor)
                        .animation(.easeOut(duration: 0.16), value: isScrubbing || isHoveringTrack)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 18)

                sliderTrack(axis: .horizontal, metrics: .standard)
                    .frame(height: 18)
                    .padding(.horizontal, 16)
            }
            .frame(width: tileSize.width, height: tileSize.height, alignment: .center)

        case .w2h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    sliderIconView(size: 13.0, badgeDiameter: 28.0)

                    Spacer(minLength: 4)

                    Text(percentageText)
                        .font(.system(size: 12.0, weight: .bold, design: .monospaced))
                        .foregroundColor(readoutColor)
                        .animation(.easeOut(duration: 0.16), value: isScrubbing || isHoveringTrack)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.50))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                sliderTrack(axis: .horizontal, metrics: .compact)
                    .frame(height: 18)
            }
            .padding(13)
            .frame(width: tileSize.width, height: tileSize.height)

        case .w3h2, .w4h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    sliderIconView(size: 14.5, badgeDiameter: 32.0)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(title)
                            .font(.system(size: 13.0, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.52))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Text(percentageText)
                        .font(.system(size: 14.5, weight: .bold, design: .monospaced))
                        .foregroundColor(readoutColor)
                        .animation(.easeOut(duration: 0.16), value: isScrubbing || isHoveringTrack)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 8)

                sliderTrack(axis: .horizontal, metrics: .standard)
                    .frame(height: 20)
            }
            .padding(14)
            .frame(width: tileSize.width, height: tileSize.height)

        case .w1h1:
            EmptyView()
        }
    }

    @ViewBuilder
    private func sliderIconView(size: CGFloat, badgeDiameter: CGFloat?) -> some View {
        let symbol = Image(systemName: currentIcon)
            .font(.system(size: size, weight: .semibold))
            .foregroundColor(activeTint)
            .contentTransition(.symbolEffect(.replace))

        let badgedSymbol = Group {
            if let badgeDiameter {
                ZStack {
                    Circle()
                        .fill(activeTint.opacity(isHoveringIcon ? 0.24 : 0.17))
                        .frame(width: badgeDiameter, height: badgeDiameter)
                    symbol
                }
            } else {
                symbol
            }
        }
        .scaleEffect((onIconTap != nil && isHoveringIcon && !isEditMode) ? 1.08 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHoveringIcon)

        if let onIconTap, !isEditMode {
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onIconTap()
            } label: {
                badgedSymbol
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHoveringIcon = hovering
                LiquidGlassSliderCursor.setPointingHand(hovering)
            }
        } else {
            badgedSymbol
        }
    }

    private func sliderTrack(axis: LiquidGlassSliderAxis, metrics: LiquidGlassSliderMetrics) -> some View {
        LiquidGlassTrackBar(
            progressFraction: Double(effectiveValue),
            tint: activeTint,
            isHovering: !isEditMode && isHoveringTrack,
            isDragging: !isEditMode && isScrubbing,
            axis: axis,
            theme: .darkCard,
            metrics: metrics,
            troughColorOverride: troughOverride,
            isInteractive: !isEditMode,
            useHighPriorityDrag: true,
            onDragChanged: { fraction in
                guard !isEditMode else { return }
                if !isScrubbing {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        isScrubbing = true
                    }
                    onDragStateChanged(true)
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                }
                if fraction <= 0.001 || fraction >= 0.999 {
                    triggerEdgeHapticIfNeeded()
                } else {
                    hitEdgeHaptic = false
                }
                let clamped = Float(fraction)
                localScrubValue = clamped
                onScrubChanged(clamped)
            },
            onDragEnded: { fraction in
                let clamped = Float(fraction)
                if !isEditMode {
                    onScrubChanged(clamped)
                }
                let wasScrubbing = isScrubbing
                localScrubValue = nil
                hitEdgeHaptic = false
                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                    isScrubbing = false
                }
                if wasScrubbing {
                    onDragStateChanged(false)
                    onScrubEnded()
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                }
            }
        )
        .onHover { hovering in
            guard !isEditMode else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                isHoveringTrack = hovering
            }
            NotchViewModel.shared?.isHoveringSlider = hovering
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
    }

    private func resetInteractionState() {
        let wasScrubbing = isScrubbing
        isScrubbing = false
        isHoveringTrack = false
        isHoveringIcon = false
        localScrubValue = nil
        hitEdgeHaptic = false
        NotchViewModel.shared?.isHoveringSlider = false
        LiquidGlassSliderCursor.resetIfPointingHand()
        if wasScrubbing {
            onDragStateChanged(false)
            onScrubEnded()
        }
    }

    private func triggerEdgeHapticIfNeeded() {
        guard !hitEdgeHaptic else { return }
        hitEdgeHaptic = true
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }
}

struct VolumeSliderTileContent: View {
    @ObservedObject var volumeObserver: VolumeObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let viewModel: NotchViewModel
    let onDragStateChanged: (Bool) -> Void

    private var subtitleText: String {
        if volumeObserver.isMuted {
            return "Sessizde"
        }
        return volumeObserver.outputDeviceName.isEmpty ? "Mac Hoparlörleri" : volumeObserver.outputDeviceName
    }

    var body: some View {
        LiquidGlassSliderScaffold(
            gridSize: gridSize,
            tileSize: tileSize,
            cellSize: cellSize,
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
            isDimmed: volumeObserver.isMuted,
            isEditMode: isEditMode,
            isHovered: isHovered,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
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
            onDragStateChanged: onDragStateChanged
        )
    }
}

struct BrightnessSliderTileContent: View {
    @ObservedObject var brightnessObserver: BrightnessObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let viewModel: NotchViewModel
    let onDragStateChanged: (Bool) -> Void

    private var displaySubtitle: String {
        ScreenHelper.cachedDisplayName
    }

    var body: some View {
        LiquidGlassSliderScaffold(
            gridSize: gridSize,
            tileSize: tileSize,
            cellSize: cellSize,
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
            isEditMode: isEditMode,
            isHovered: isHovered,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onScrubChanged: { level in
                viewModel.markControlCenterSliderInteraction(module: .brightnessSlider)
                brightnessObserver.setBrightness(level)
            },
            onScrubEnded: {
                viewModel.endControlCenterSliderInteraction(delay: 0.45)
            },
            onDragStateChanged: onDragStateChanged
        )
    }
}

struct KeyboardBrightnessSliderTileContent: View {
    @ObservedObject var kbObserver: KeyboardBrightnessObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let viewModel: NotchViewModel
    let onDragStateChanged: (Bool) -> Void

    var body: some View {
        LiquidGlassSliderScaffold(
            gridSize: gridSize,
            tileSize: tileSize,
            cellSize: cellSize,
            title: "Klavye Işığı",
            subtitle: "Arka Işık",
            value: kbObserver.brightness,
            iconProvider: { level in
                level < 0.45 ? "light.min" : "light.max"
            },
            accentColor: ControlModuleKind.keyboardBrightnessSlider.accentColor,
            isEditMode: isEditMode,
            isHovered: isHovered,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onScrubChanged: { level in
                viewModel.markControlCenterSliderInteraction(module: .keyboardBrightnessSlider)
                kbObserver.setBrightness(level)
            },
            onScrubEnded: {
                viewModel.endControlCenterSliderInteraction(delay: 0.45)
            },
            onDragStateChanged: onDragStateChanged
        )
    }
}

// MARK: - 1x1 Compact Ring Variants for Sliders

struct CompactRingBadgeTile: View {
    let progress: Double
    let systemIcon: String
    let accentColor: Color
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
                    gridSize: .w1h1,
                    cellSize: cellSize,
                    accentColor: accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 2.2)
                    .frame(width: 45, height: 45)

                Circle()
                    .trim(from: 0, to: progress <= 0.005 ? 0.0 : max(0.03, min(1.0, progress)))
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 45, height: 45)

                Image(systemName: systemIcon)
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundColor(progress > 0.005 ? .white : accentColor)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .buttonStyle(ControlTilePressStyle())
    }
}

struct VolumeCompactBadgeTile: View {
    @ObservedObject var volumeObserver: VolumeObserver
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var iconName: String {
        if volumeObserver.isMuted || volumeObserver.volume <= 0.01 {
            return "speaker.slash.fill"
        } else if volumeObserver.volume < 0.34 {
            return "speaker.wave.1.fill"
        } else if volumeObserver.volume < 0.67 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    var body: some View {
        CompactRingBadgeTile(
            progress: volumeObserver.isMuted ? 0.0 : Double(volumeObserver.volume),
            systemIcon: iconName,
            accentColor: volumeObserver.isMuted ? .notchRed : ControlModuleKind.volumeSlider.accentColor,
            cellSize: cellSize,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

struct BrightnessCompactBadgeTile: View {
    @ObservedObject var brightnessObserver: BrightnessObserver
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var iconName: String {
        if brightnessObserver.brightness <= 0.02 {
            return "sun.min"
        } else if brightnessObserver.brightness < 0.45 {
            return "sun.min.fill"
        } else {
            return "sun.max.fill"
        }
    }

    var body: some View {
        CompactRingBadgeTile(
            progress: Double(brightnessObserver.brightness),
            systemIcon: iconName,
            accentColor: ControlModuleKind.brightnessSlider.accentColor,
            cellSize: cellSize,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

struct KeyboardCompactBadgeTile: View {
    @ObservedObject var kbObserver: KeyboardBrightnessObserver
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var iconName: String {
        kbObserver.brightness < 0.45 ? "light.min" : "light.max"
    }

    var body: some View {
        CompactRingBadgeTile(
            progress: Double(kbObserver.brightness),
            systemIcon: iconName,
            accentColor: ControlModuleKind.keyboardBrightnessSlider.accentColor,
            cellSize: cellSize,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}
