//
//  ControlModuleTileView.swift
//  DynamicNotch
//
//  Dynamic multi-size (1x1, 2x1, 1x2, 2x2, 4x1) iOS 26 Liquid Glass Control Center
//  module renderer with live observer bindings, interactive scrub sliders,
//  connectivity cluster orbs, now-playing controls, and utility badges.
//

import SwiftUI
import AppKit

struct ControlModuleTileView: View {

    let item: ControlCenterItem
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isSelected: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isDraggingOrResizing: Bool
    let viewModel: NotchViewModel
    let onSliderDragStateChanged: (Bool) -> Void
    let onExecute: () -> Void
    var onCustomizeShortcuts: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Group {
                if item.kind.isContinuousSlider && gridSize != .w1h1 {
                    sliderBody
                } else {
                    standardTileBody
                }
            }
            .allowsHitTesting(!isEditMode)

            if isEditMode {
                LiquidGlassTileShape(gridSize: gridSize, cellSize: cellSize)
                    .fill(Color.white.opacity(0.001))
            }
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .contentShape(LiquidGlassTileShape(gridSize: gridSize, cellSize: cellSize))
    }

    // MARK: - Continuous Sliders

    @ViewBuilder
    private var sliderBody: some View {
        switch item.kind {
        case .volumeSlider:
            VolumeSliderTileContent(
                volumeObserver: viewModel.volumeObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                viewModel: viewModel,
                onDragStateChanged: onSliderDragStateChanged
            )
        case .brightnessSlider:
            BrightnessSliderTileContent(
                brightnessObserver: viewModel.brightnessObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                viewModel: viewModel,
                onDragStateChanged: onSliderDragStateChanged
            )
        case .keyboardBrightnessSlider:
            KeyboardBrightnessSliderTileContent(
                kbObserver: viewModel.keyboardBrightnessObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                viewModel: viewModel,
                onDragStateChanged: onSliderDragStateChanged
            )
        default:
            EmptyView()
        }
    }

    // MARK: - Standard & Live Widget Tiles

    @ViewBuilder
    private var standardTileBody: some View {
        switch item.kind {
        case .mediaPlayer:
            MediaTileContent(
                mediaObserver: viewModel.mediaObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .connectivityCluster:
            ConnectivityClusterTileContent(
                controls: item.resolvedConnectivityItems(for: gridSize),
                networkObserver: viewModel.networkObserver,
                bluetoothObserver: viewModel.bluetoothObserver,
                focusObserver: viewModel.focusObserver,
                volumeObserver: viewModel.volumeObserver,
                timerObserver: viewModel.timerObserver,
                clipboardObserver: viewModel.clipboardObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                viewModel: viewModel
            )

        case .volumeSlider:
            VolumeCompactBadgeTile(
                volumeObserver: viewModel.volumeObserver,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .brightnessSlider:
            BrightnessCompactBadgeTile(
                brightnessObserver: viewModel.brightnessObserver,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .keyboardBrightnessSlider:
            KeyboardCompactBadgeTile(
                kbObserver: viewModel.keyboardBrightnessObserver,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .batteryStatus:
            BatteryTileContent(
                batteryObserver: viewModel.batteryObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .focus:
            FocusTileContent(
                focusObserver: viewModel.focusObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .mute:
            MuteTileContent(
                volumeObserver: viewModel.volumeObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .sound:
            SoundTileContent(
                volumeObserver: viewModel.volumeObserver,
                bluetoothObserver: viewModel.bluetoothObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .timer:
            TimerTileContent(
                timerObserver: viewModel.timerObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .spaces:
            SpacesTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                viewModel: viewModel,
                onExecute: onExecute
            )

        case .clipboard:
            ClipboardTileContent(
                clipboardObserver: viewModel.clipboardObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .calendar:
            CalendarTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .reminders:
            RemindersTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .keepAwake:
            KeepAwakeTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .micMute:
            MicMuteTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .appearance:
            AppearanceTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .downloads:
            DownloadsTileContent(
                downloadObserver: viewModel.downloadObserver,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .shortcuts:
            ShortcutsTileContent(
                item: item,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isEditMode: isEditMode,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute,
                onCustomize: onCustomizeShortcuts
            )

        case .shelf:
            ShelfTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .eject:
            EjectTileContent(
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .notes, .mirror, .screenshotOCR, .lockScreen, .scribble:
            GenericUtilityTileContent(
                kind: item.kind,
                gridSize: gridSize,
                tileSize: tileSize,
                cellSize: cellSize,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )
        }
    }
}

// MARK: - 1. Unified Apple Liquid Glass Interactive Slider Engine

private struct LiquidGlassSliderScaffold: View {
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
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .clipShape(tileShape)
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

private struct VolumeSliderTileContent: View {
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

private struct BrightnessSliderTileContent: View {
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
        let raw = (NSScreen.main?.localizedName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty || raw.lowercased().contains("built-in") {
            return "Dahili Ekran"
        }
        return raw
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

private struct KeyboardBrightnessSliderTileContent: View {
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

private struct CompactRingBadgeTile: View {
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

private struct VolumeCompactBadgeTile: View {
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

private struct BrightnessCompactBadgeTile: View {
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

private struct KeyboardCompactBadgeTile: View {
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

// MARK: - 2. Flagship Media Player Widget (2x2 / 2x1 / 4x1)

private struct MediaTileContent: View {
    @ObservedObject var mediaObserver: MediaObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var track: NowPlayingInfo? { mediaObserver.currentTrack }
    private var tint: Color { track?.accentColor ?? ControlModuleKind.mediaPlayer.accentColor }

    var body: some View {
        ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: tint,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            ambientArtworkGlow

            switch gridSize {
            case .w2h2:
                w2h2Body
            case .w3h2, .w4h2:
                landscapeWideBody
            case .w2h1:
                w2h1Body
            case .w3h1:
                w3h1Body
            case .w4h1:
                w4h1Body
            default:
                w2h1Body
            }
        }
        .clipShape(LiquidGlassTileShape(gridSize: gridSize, cellSize: cellSize))
    }

    @ViewBuilder
    private var ambientArtworkGlow: some View {
        if let img = track?.artwork {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: tileSize.width * 0.75, height: tileSize.height * 0.75)
                .clipped()
                .blur(radius: 26)
                .opacity(0.28)
                .frame(width: tileSize.width, height: tileSize.height, alignment: .topLeading)
                .allowsHitTesting(false)
        } else if track != nil {
            RadialGradient(
                colors: [tint.opacity(0.16), .clear],
                center: .topLeading,
                startRadius: 4,
                endRadius: tileSize.width * 0.8
            )
            .allowsHitTesting(false)
        }
    }

    private func artworkView(size: CGFloat, cornerRadius: CGFloat) -> some View {
        ZStack {
            if let img = track?.artwork {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.45), Color.white.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.44, weight: .semibold))
                            .foregroundColor(.white.opacity(0.88))
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
        )
    }

    private var w2h2Body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top Row: Concentric Album Art + Live Audio Waveform / AirPlay Orb
            HStack(alignment: .top, spacing: 0) {
                Button {
                    onExecute()
                } label: {
                    artworkView(size: 38, cornerRadius: 12)
                }
                .buttonStyle(ControlTilePressStyle())

                Spacer(minLength: 4)

                ZStack {
                    Circle()
                        .fill(Color.white.opacity(track != nil ? 0.07 : 0.06))
                        .frame(width: 26, height: 26)

                    if let track {
                        AudioVisualizerView(
                            isPlaying: track.isPlaying,
                            tint: tint,
                            trackInfo: track,
                            isCompact: false
                        )
                    } else {
                        Image(systemName: "airplayaudio")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                    }
                }
            }

            Spacer(minLength: 4)

            // Title & Artist (Native SF Pro)
            VStack(alignment: .leading, spacing: 1.5) {
                if let track {
                    MarqueeText(
                        text: track.title,
                        font: .system(size: 12.5, weight: .semibold),
                        nsFont: .systemFont(ofSize: 12.5, weight: .semibold),
                        containerWidth: max(44.0, tileSize.width - 24.0),
                        isPaused: isDraggingOrResizing
                    )
                    .foregroundColor(.white)

                    Text(track.artist.isEmpty ? track.appName : track.artist)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .lineLimit(1)
                } else {
                    Text("Çalan Yok")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                    Text("Oynatmak için dokun")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                        .lineLimit(1)
                }
            }
            .onTapGesture {
                onExecute()
            }

            Spacer(minLength: 4)

            // Transport Controls
            HStack(spacing: 0) {
                transportButton(systemImage: "backward.fill", iconSize: 13) {
                    mediaObserver.previousTrack()
                }
                Spacer()
                playPauseButton(iconSize: 13.5)
                Spacer()
                transportButton(systemImage: "forward.fill", iconSize: 13) {
                    mediaObserver.nextTrack()
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(12)
    }

    private var w2h1Body: some View {
        HStack(spacing: 8) {
            Button {
                onExecute()
            } label: {
                artworkView(size: 36, cornerRadius: 18)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 1) {
                Text(track?.title ?? "Çalan Yok")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(track?.artist.isEmpty == false ? track!.artist : "Medya")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.54))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            playPauseButton(iconSize: 12.5)
        }
        .padding(.horizontal, 10)
    }

    private var w3h1Body: some View {
        HStack(spacing: 8) {
            Button {
                onExecute()
            } label: {
                artworkView(size: 38, cornerRadius: 19)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 1.5) {
                if let track {
                    MarqueeText(
                        text: track.title,
                        font: .system(size: 11.5, weight: .semibold),
                        nsFont: .systemFont(ofSize: 11.5, weight: .semibold),
                        containerWidth: max(36.0, tileSize.width - 132.0),
                        isPaused: isDraggingOrResizing
                    )
                    .foregroundColor(.white)

                    Text(track.artist.isEmpty ? track.appName : track.artist)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .lineLimit(1)
                } else {
                    Text("Çalan Yok")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.90))
                    Text("Oynatıcıyı aç")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onTapGesture {
                onExecute()
            }

            HStack(spacing: 4) {
                transportButton(systemImage: "backward.fill", iconSize: 12) {
                    mediaObserver.previousTrack()
                }
                playPauseButton(iconSize: 13)
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 10)
    }

    private var landscapeWideBody: some View {
        let artDim: CGFloat = gridSize == .w4h2 ? 84.0 : 68.0
        let rightTextWidth = max(44.0, tileSize.width - artDim - 38.0)

        return HStack(spacing: 12) {
            Button {
                onExecute()
            } label: {
                artworkView(size: artDim, cornerRadius: 12)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if let track {
                        AudioVisualizerView(
                            isPlaying: track.isPlaying,
                            tint: tint,
                            trackInfo: track,
                            isCompact: true
                        )
                    } else {
                        Image(systemName: "airplayaudio")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    Text(track?.appName.isEmpty == false ? track!.appName : "Medya")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 1.5) {
                    if let track {
                        MarqueeText(
                            text: track.title,
                            font: .system(size: 13, weight: .semibold),
                            nsFont: .systemFont(ofSize: 13, weight: .semibold),
                            containerWidth: rightTextWidth,
                            isPaused: isDraggingOrResizing
                        )
                        .foregroundColor(.white)

                        Text(track.artist.isEmpty ? track.appName : track.artist)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.56))
                            .lineLimit(1)
                    } else {
                        Text("Çalan Yok")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                        Text("Oynatmak için dokun")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                }
                .onTapGesture {
                    onExecute()
                }

                Spacer(minLength: 6)

                HStack(spacing: gridSize == .w4h2 ? 12 : 6) {
                    transportButton(systemImage: "backward.fill", iconSize: 13) {
                        mediaObserver.previousTrack()
                    }
                    playPauseButton(iconSize: 13.5)
                    transportButton(systemImage: "forward.fill", iconSize: 13) {
                        mediaObserver.nextTrack()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
    }

    private var w4h1Body: some View {
        HStack(spacing: 10) {
            Button {
                onExecute()
            } label: {
                artworkView(size: 38, cornerRadius: 19)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 1.5) {
                if let track {
                    MarqueeText(
                        text: track.title,
                        font: .system(size: 12, weight: .semibold),
                        nsFont: .systemFont(ofSize: 12, weight: .semibold),
                        containerWidth: max(44.0, tileSize.width - 174.0),
                        isPaused: isDraggingOrResizing
                    )
                    .foregroundColor(.white)

                    Text(track.artist.isEmpty ? track.appName : track.artist)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .lineLimit(1)
                } else {
                    Text("Medya Hazır")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.90))
                    Text("Oynatıcıyı aç")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onTapGesture {
                onExecute()
            }

            HStack(spacing: 8) {
                transportButton(systemImage: "backward.fill", iconSize: 12.5) {
                    mediaObserver.previousTrack()
                }
                playPauseButton(iconSize: 13.5)
                transportButton(systemImage: "forward.fill", iconSize: 12.5) {
                    mediaObserver.nextTrack()
                }
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 10)
    }

    private func transportButton(systemImage: String, iconSize: CGFloat, action: @escaping () -> Void) -> some View {
        MediaTransportButton(
            systemImage: systemImage,
            iconSize: iconSize,
            isPrimary: false,
            isPlaying: false,
            action: action
        )
    }

    private func playPauseButton(iconSize: CGFloat) -> some View {
        let playing = (track?.isPlaying == true)
        return MediaTransportButton(
            systemImage: playing ? "pause.fill" : "play.fill",
            iconSize: iconSize,
            isPrimary: true,
            isPlaying: playing
        ) {
            mediaObserver.togglePlayPause()
        }
    }
}

private struct MediaTransportButton: View {
    let systemImage: String
    let iconSize: CGFloat
    var isPrimary: Bool = false
    var isPlaying: Bool = false
    let action: () -> Void

    @State private var isHovered: Bool = false

    private var frameSize: CGFloat {
        isPrimary ? 28 : 26
    }

    private var backgroundFill: Color {
        if isPrimary {
            return isPlaying
                ? Color.white
                : Color.white.opacity(isHovered ? 0.22 : 0.13)
        }
        return Color.white.opacity(isHovered ? 0.12 : 0.0)
    }

    private var iconForeground: Color {
        if isPrimary {
            return isPlaying ? .black : .white
        }
        return .white.opacity(isHovered ? 1.0 : 0.78)
    }

    private var opticalOffsetX: CGFloat {
        (isPrimary && !isPlaying) ? 1.0 : 0.0
    }

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: isPrimary ? .bold : .semibold))
                .foregroundColor(iconForeground)
                .offset(x: opticalOffsetX)
                .frame(width: frameSize, height: frameSize)
                .background(
                    Circle()
                        .fill(backgroundFill)
                )
        }
        .buttonStyle(ControlTilePressStyle())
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

// MARK: - 3. Connectivity Cluster Widget (Customizable Controls up to colSpan × rowSpan)

private struct ConnectivityClusterTileContent: View {
    let controls: [ConnectivityControlKind]
    @ObservedObject var networkObserver: NetworkObserver
    @ObservedObject var bluetoothObserver: BluetoothObserver
    @ObservedObject var focusObserver: FocusObserver
    @ObservedObject var volumeObserver: VolumeObserver
    @ObservedObject var timerObserver: TimerObserver
    @ObservedObject var clipboardObserver: ClipboardObserver
    @ObservedObject private var hotspotManager = HotspotManager.shared
    @ObservedObject private var externalDriveManager = ExternalDriveManager.shared
    @ObservedObject private var manager = ControlCenterManager.shared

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
                            .fill(manager.useBlackIconBackgrounds ? Color.black : (desc.isActive ? desc.color : Color.white.opacity(0.09)))
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        manager.useBlackIconBackgrounds ? Color.white.opacity(0.16) : Color.clear,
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
                    .fill(manager.useBlackIconBackgrounds ? Color.black : (desc.isActive ? desc.color : Color.clear))
                    .overlay(
                        Circle()
                            .strokeBorder(
                                manager.useBlackIconBackgrounds ? Color.white.opacity(0.16) : Color.clear,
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

private struct ConnectivityOrbButton: View {
    let systemImage: String
    let isActive: Bool
    let activeColor: Color
    var size: CGFloat = 44
    let help: String
    let action: () -> Void

    @ObservedObject private var manager = ControlCenterManager.shared
    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            ZStack {
                if manager.useBlackIconBackgrounds {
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
                        manager.useBlackIconBackgrounds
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

// MARK: - 4. Live Status & Utility Tiles

private struct BatteryTileContent: View {
    @ObservedObject var batteryObserver: BatteryObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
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
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: batteryObserver.isCharging ? .notchGreen : (batteryObserver.percentage <= 20 ? .notchRed : .notchGreen),
                    isActive: batteryObserver.isCharging,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                if gridSize == .w1h1 {
                    ZStack(alignment: .topTrailing) {
                        CircularBatteryView(percentage: batteryObserver.percentage, size: 38, lineWidth: 3.2)
                        if batteryObserver.isCharging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundColor(.notchGreen)
                                .padding(2.5)
                                .background(Circle().fill(Color.black.opacity(0.75)))
                                .offset(x: 3, y: -2)
                        }
                    }
                } else if gridSize == .w2h2 || gridSize == .w3h2 {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            CircularBatteryView(percentage: batteryObserver.percentage, size: 46, lineWidth: 3.6)
                            Spacer()
                            if batteryObserver.isCharging {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.notchGreen)
                                    .padding(6)
                                    .background(Circle().fill(Color.notchGreen.opacity(0.16)))
                            }
                        }
                        Spacer(minLength: 6)
                        Text("%\(batteryObserver.percentage)")
                            .font(.system(size: 15, weight: .bold))
                            .monospacedDigit()
                            .foregroundColor(.white)
                        Text(batteryObserver.isCharging ? "Şarj Oluyor" : "Pil Gücü")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.56))
                            .lineLimit(1)
                    }
                    .padding(12)
                } else {
                    HStack(spacing: 9) {
                        CircularBatteryView(percentage: batteryObserver.percentage, size: 32, lineWidth: 3.0)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("%\(batteryObserver.percentage)")
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundColor(.white)
                            Text(batteryObserver.isCharging ? "Şarj Oluyor" : "Pil Gücü")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.54))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                }
            }
        }
        .buttonStyle(ControlTilePressStyle())
    }
}

private struct FocusTileContent: View {
    @ObservedObject var focusObserver: FocusObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .focus,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: focusObserver.isFocusActive,
            activeSubtitle: focusObserver.isFocusActive ? "Açık" : "Kapalı",
            iconOverride: focusObserver.isFocusActive ? "moon.fill" : "moon",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

private struct MuteTileContent: View {
    @ObservedObject var volumeObserver: VolumeObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .mute,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: volumeObserver.isMuted,
            activeSubtitle: volumeObserver.isMuted ? "Sessiz" : "Ses Açık",
            iconOverride: volumeObserver.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

// MARK: - Shared Native Apple Card & Capsule Primitives

private struct AppleTileCardHeader<Trailing: View>: View {
    let icon: String
    var iconColor: Color? = nil
    let title: String
    var subtitle: String? = nil
    var trailingIcon: String = "chevron.right"
    var isCompactWidth: Bool = false
    var showSubtitleOnCompact: Bool = false
    var helpText: String = ""
    let onExecute: () -> Void
    @ViewBuilder var trailingAccessory: () -> Trailing

    @State private var isHovered: Bool = false

    init(
        icon: String,
        iconColor: Color? = nil,
        title: String,
        subtitle: String? = nil,
        trailingIcon: String = "chevron.right",
        isCompactWidth: Bool = false,
        showSubtitleOnCompact: Bool = false,
        helpText: String = "",
        onExecute: @escaping () -> Void,
        @ViewBuilder trailingAccessory: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.icon = icon
        self.iconColor = iconColor
        self.title = title
        self.subtitle = subtitle
        self.trailingIcon = trailingIcon
        self.isCompactWidth = isCompactWidth
        self.showSubtitleOnCompact = showSubtitleOnCompact
        self.helpText = helpText
        self.onExecute = onExecute
        self.trailingAccessory = trailingAccessory
    }

    var body: some View {
        let displaysSubtitle = (subtitle != nil) && (!isCompactWidth || showSubtitleOnCompact)
        HStack(alignment: displaysSubtitle ? .top : .center, spacing: 6) {
            Button {
                onExecute()
            } label: {
                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Image(systemName: icon)
                            .font(.system(size: isCompactWidth ? 10.5 : 11.5, weight: .semibold))
                            .foregroundColor(iconColor ?? .white.opacity(isHovered ? 0.96 : 0.78))

                        Text(title)
                            .font(.system(size: isCompactWidth ? 10.5 : 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }

                    if let subtitle, displaysSubtitle {
                        Text(subtitle)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(ControlTilePressStyle())
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.14)) {
                    isHovered = hovering
                }
            }
            .help(helpText)

            trailingAccessory()

            Button {
                onExecute()
            } label: {
                Image(systemName: trailingIcon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(isHovered ? 0.78 : 0.36))
                    .padding(.top, displaysSubtitle ? 2 : 0)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ControlTilePressStyle())
            .help(helpText)
        }
    }
}

private struct AppleHorizontalBarShell<Content: View>: View {
    let gridSize: ControlGridSize
    let cellSize: CGFloat
    let icon: String
    var iconColor: Color? = nil
    var isLauncherActive: Bool = false
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let helpText: String
    let onExecute: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var isLauncherHovered: Bool = false

    private var isWide4: Bool { gridSize == .w4h1 }

    var body: some View {
        ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: .white,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            HStack(spacing: isWide4 ? 8 : 6) {
                Button {
                    onExecute()
                } label: {
                    Image(systemName: icon)
                        .font(.system(size: isWide4 ? 14.5 : 13.5, weight: .semibold))
                        .foregroundColor(
                            isLauncherActive
                                ? Color.black.opacity(0.88)
                                : (iconColor ?? .white.opacity(isLauncherHovered ? 0.98 : 0.74))
                        )
                        .frame(width: isWide4 ? 34 : 28, height: 40)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    isLauncherActive
                                        ? Color(white: isLauncherHovered ? 1.0 : 0.96)
                                        : Color.white.opacity(isLauncherHovered ? 0.10 : 0.0)
                                )
                        )
                }
                .buttonStyle(ControlTilePressStyle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isLauncherHovered = hovering
                    }
                }
                .help(helpText)

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 1, height: 18)

                content()
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
            }
            .padding(.horizontal, 8)
        }
    }
}

private struct AppleControlToggleButton<ShapeType: InsettableShape>: View {
    var icon: String? = nil
    let title: String
    var subtitle: String? = nil
    let isActive: Bool
    let shape: ShapeType
    var fontSize: CGFloat = 12.5
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: max(10, fontSize - 1.5), weight: isActive ? .bold : .semibold))
                }

                if let subtitle, !subtitle.isEmpty {
                    VStack(alignment: .leading, spacing: 0.5) {
                        Text(title)
                            .font(.system(size: fontSize, weight: isActive ? .bold : .semibold))
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .opacity(0.68)
                            .lineLimit(1)
                    }
                } else {
                    Text(title)
                        .font(.system(size: fontSize, weight: isActive ? .bold : .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundColor(
                isActive
                    ? Color.black.opacity(0.88)
                    : Color.white.opacity(isHovered ? 0.96 : 0.76)
            )
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                Group {
                    if isActive {
                        shape.fill(Color(white: isHovered ? 1.0 : 0.96))
                    } else {
                        AppleSpaceHairlineSurface(shape: shape, isHovered: isHovered)
                    }
                }
            )
        }
        .buttonStyle(ControlTilePressStyle())
        .help(helpText)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Sound & AirPods Output Route Tile

private struct SoundTileContent: View {
    @ObservedObject var volumeObserver: VolumeObserver
    @ObservedObject var bluetoothObserver: BluetoothObserver
    @ObservedObject private var audioManager = AudioDeviceManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var activeDeviceName: String {
        audioManager.currentDefaultDevice?.name ?? volumeObserver.outputDeviceName
    }

    private func compactBatteryBadge(for device: AudioDeviceItem) -> String? {
        guard device.transportType == .bluetooth else { return nil }
        let ap = bluetoothObserver.airPodsBattery(for: device.name)
        if ap.hasAnyData {
            if let l = ap.left, let r = ap.right {
                return "%\((l + r) / 2)"
            }
            if let val = ap.left ?? ap.right ?? ap.caseLevel {
                return "%\(val)"
            }
        }
        if let pct = bluetoothObserver.batteryPercentage(for: device.name) {
            return "%\(pct)"
        }
        return nil
    }

    private func detailedBatteryText(for device: AudioDeviceItem) -> String? {
        guard device.transportType == .bluetooth else { return nil }
        let ap = bluetoothObserver.airPodsBattery(for: device.name)
        if ap.hasAnyData {
            let parts = [
                ap.left.map { "S:%\($0)" },
                ap.right.map { "Sğ:%\($0)" },
                ap.caseLevel.map { "K:%\($0)" }
            ].compactMap { $0 }
            if !parts.isEmpty {
                return parts.joined(separator: " · ")
            }
        }
        if let pct = bluetoothObserver.batteryPercentage(for: device.name) {
            return "Pil %\(pct)"
        }
        return nil
    }

    private var compactSubtitle: String {
        if let active = audioManager.currentDefaultDevice, let badge = compactBatteryBadge(for: active) {
            return "\(active.name) · \(badge)"
        }
        return activeDeviceName
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .sound,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                activeSubtitle: compactSubtitle,
                iconOverride: audioManager.currentDefaultDevice?.sfSymbol,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            let maxDevices = gridSize == .w4h1 ? 3 : 2
            let devices = Array(audioManager.outputDevices.prefix(maxDevices))
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: audioManager.currentDefaultDevice?.sfSymbol ?? "airpodspro",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Ses Çıkış Aygıtları",
                onExecute: onExecute
            ) {
                if devices.isEmpty {
                    AppleControlToggleButton(
                        title: "Çıkış Seç",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 12,
                        action: onExecute
                    )
                } else {
                    HStack(spacing: gridSize == .w4h1 ? 6 : 5) {
                        ForEach(devices) { device in
                            SoundOutputCapsuleButton(
                                device: device,
                                batteryText: compactBatteryBadge(for: device),
                                isCapsule: true
                            ) {
                                if !isEditMode {
                                    audioManager.setDefaultOutputDevice(device)
                                }
                            }
                        }
                    }
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let isFourWide = (gridSize == .w4h2)
            let devices = Array(audioManager.outputDevices.prefix(isFourWide ? 4 : 2))
            let activeBattery = audioManager.currentDefaultDevice.flatMap { detailedBatteryText(for: $0) }

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.sound.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: audioManager.currentDefaultDevice?.sfSymbol ?? "airpodspro",
                        title: isCompact ? "Ses Çıkışı" : activeDeviceName,
                        subtitle: activeBattery ?? (isCompact ? nil : "Ses Çıkışı"),
                        isCompactWidth: isCompact,
                        helpText: "Ses Çıkışı Seçiciyi Aç",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if devices.isEmpty {
                        AppleControlToggleButton(
                            icon: "speaker.wave.2.fill",
                            title: "Çıkış Seç",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    } else if isFourWide && devices.count > 2 {
                        let firstRowCount = Int(ceil(Double(devices.count) / 2.0))
                        let top = Array(devices.prefix(firstRowCount))
                        let bottom = Array(devices.dropFirst(firstRowCount))
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(top) { device in
                                    SoundOutputCapsuleButton(
                                        device: device,
                                        batteryText: compactBatteryBadge(for: device),
                                        isCapsule: false
                                    ) {
                                        if !isEditMode {
                                            audioManager.setDefaultOutputDevice(device)
                                        }
                                    }
                                }
                            }
                            HStack(spacing: 6) {
                                ForEach(bottom) { device in
                                    SoundOutputCapsuleButton(
                                        device: device,
                                        batteryText: compactBatteryBadge(for: device),
                                        isCapsule: false
                                    ) {
                                        if !isEditMode {
                                            audioManager.setDefaultOutputDevice(device)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(devices) { device in
                                SoundOutputCapsuleButton(
                                    device: device,
                                    batteryText: compactBatteryBadge(for: device),
                                    isCapsule: false
                                ) {
                                    if !isEditMode {
                                        audioManager.setDefaultOutputDevice(device)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

private struct SoundOutputCapsuleButton: View {
    let device: AudioDeviceItem
    let batteryText: String?
    let isCapsule: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let isActive = device.isCurrentDefault
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: device.sfSymbol)
                    .font(.system(size: 11, weight: isActive ? .bold : .semibold))

                Text(device.name)
                    .font(.system(size: 11, weight: isActive ? .bold : .medium))
                    .lineLimit(1)

                if !isCapsule {
                    Spacer(minLength: 2)
                }

                if let batteryText {
                    Text(batteryText)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .opacity(isActive ? 0.72 : 0.65)
                } else if isActive && !isCapsule {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                }
            }
            .foregroundColor(
                isActive
                    ? Color.black.opacity(0.88)
                    : Color.white.opacity(isHovered ? 0.96 : 0.76)
            )
            .padding(.horizontal, isCapsule ? 8 : 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                Group {
                    if isCapsule {
                        if isActive {
                            Capsule(style: .continuous).fill(Color(white: isHovered ? 1.0 : 0.96))
                        } else {
                            AppleSpaceHairlineSurface(shape: Capsule(style: .continuous), isHovered: isHovered)
                        }
                    } else {
                        if isActive {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: isHovered ? 1.0 : 0.96))
                        } else {
                            AppleSpaceHairlineSurface(shape: RoundedRectangle(cornerRadius: 10, style: .continuous), isHovered: isHovered)
                        }
                    }
                }
            )
        }
        .buttonStyle(ControlTilePressStyle())
        .help(device.name)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

private struct TimerTileContent: View {
    @ObservedObject var timerObserver: TimerObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        if let active = timerObserver.activeTimer, !active.isExpired {
            if active.isPaused {
                renderActiveTimer(active)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0)) { _ in
                    renderActiveTimer(active)
                }
            }
        } else {
            StandardSymbolTileScaffold(
                kind: .timer,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                activeSubtitle: "Zamanlayıcı Kur",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )
        }
    }

    private func renderActiveTimer(_ timer: TimerItem) -> some View {
        StandardSymbolTileScaffold(
            kind: .timer,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: true,
            activeBadgeText: gridSize == .w1h1 ? nil : timer.compactFormattedRemaining,
            activeSubtitle: timer.compactFormattedRemaining,
            compactCenterText: gridSize == .w1h1 ? timer.compactFormattedRemaining : nil,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

// MARK: - Live Clipboard History Tile

private struct ClipboardTileContent: View {
    @ObservedObject var clipboardObserver: ClipboardObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    @State private var copiedItemID: UUID? = nil
    @State private var copiedResetWorkItem: DispatchWorkItem? = nil

    private var count: Int { clipboardObserver.clipboardItems.count }
    private var latestText: String {
        clipboardObserver.clipboardItems.first?.displayName ?? (count > 0 ? "\(count) öğe" : "Boş")
    }

    private func copyItem(_ item: ClipboardObserver.ClipboardItem) {
        guard !isEditMode else { return }
        clipboardObserver.copyBackToClipboard(item)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        copiedResetWorkItem?.cancel()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            copiedItemID = item.id
        }
        let work = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.2)) {
                if copiedItemID == item.id {
                    copiedItemID = nil
                }
            }
        }
        copiedResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .clipboard,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                countBadge: count > 0 ? count : nil,
                activeSubtitle: latestText,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.clipboard.systemImage,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Pano Geçmişini Aç",
                onExecute: onExecute
            ) {
                if let latest = clipboardObserver.clipboardItems.first {
                    let isCopied = (copiedItemID == latest.id)
                    AppleControlToggleButton(
                        icon: isCopied ? "checkmark" : latest.type.systemIcon,
                        title: isCopied ? "Kopyalandı" : latest.displayName,
                        isActive: isCopied,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        helpText: "Tek tıkla kopyala: \(latest.displayName)"
                    ) {
                        copyItem(latest)
                    }
                } else {
                    AppleControlToggleButton(
                        title: "Pano boş",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let visibleItems = Array(clipboardObserver.clipboardItems.prefix(2))

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.clipboard.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.clipboard.systemImage,
                        title: "Pano",
                        subtitle: count > 0 ? "\(count) öğe" : "Boş",
                        isCompactWidth: isCompact,
                        helpText: "Pano Geçmişini Aç",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if visibleItems.isEmpty {
                        AppleControlToggleButton(
                            title: "Pano boş",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(visibleItems) { item in
                                let isCopied = (copiedItemID == item.id)
                                Button {
                                    copyItem(item)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: isCopied ? "checkmark" : item.type.systemIcon)
                                            .font(.system(size: 10.5, weight: isCopied ? .bold : .semibold))
                                        Text(isCopied ? "Kopyalandı" : item.displayName)
                                            .font(.system(size: 11, weight: isCopied ? .bold : .medium))
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .foregroundColor(
                                        isCopied
                                            ? Color.black.opacity(0.88)
                                            : Color.white.opacity(0.82)
                                    )
                                    .padding(.horizontal, 9)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(
                                        Group {
                                            if isCopied {
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(Color(white: 0.96))
                                            } else {
                                                AppleSpaceHairlineSurface(
                                                    shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                                    isHovered: false
                                                )
                                            }
                                        }
                                    )
                                }
                                .buttonStyle(ControlTilePressStyle())
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

// MARK: - Live Calendar Card Tile

private struct CalendarTileContent: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var manager = ControlCenterManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private var subtitle: String {
        if let next = calendarManager.activeOrNextEvent {
            return next.title
        }
        if !calendarManager.todayEvents.isEmpty {
            return "\(calendarManager.todayEvents.count) Etkinlik"
        }
        if let reminder = calendarManager.todayReminders.first {
            return reminder.title
        }
        if calendarManager.authorizationStatus == .denied || calendarManager.authorizationStatus == .restricted {
            return "İzin Gerekli"
        }
        return "Etkinlik Yok"
    }

    private var primaryItem: CalendarEventItem? {
        calendarManager.activeOrNextEvent
            ?? calendarManager.todayEvents.first
            ?? calendarManager.todayReminders.first
    }

    var body: some View {
        switch gridSize {
        case .w1h1:
            Button {
                onExecute()
            } label: {
                ZStack {
                    ControlCenterGlassLensSurface(
                        gridSize: gridSize,
                        cellSize: cellSize,
                        accentColor: ControlModuleKind.calendar.accentColor,
                        isActive: calendarManager.isMeetingActiveOrImminent,
                        isHovered: isHovered,
                        isPressed: isPressed,
                        isSelected: isSelected,
                        isDraggingOrResizing: isDraggingOrResizing,
                        usesSolidActiveFill: false,
                        usesVibrantAccentFill: true,
                        useBlackIconBackground: manager.useBlackIconBackgrounds
                    )

                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let weekday = Self.weekdayFormatter.string(from: context.date)
                            .replacingOccurrences(of: ".", with: "")
                            .uppercased(with: Locale.current)
                        let day = Self.dayFormatter.string(from: context.date)

                        ZStack(alignment: .topTrailing) {
                            VStack(spacing: -1) {
                                Text(weekday)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white.opacity(0.84))
                                    .lineLimit(1)
                                Text(day)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            .frame(width: 28, height: 30)

                            if calendarManager.todayScheduleCount > 0 {
                                Text("\(min(calendarManager.todayScheduleCount, 99))")
                                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    .foregroundColor(
                                        manager.useBlackIconBackgrounds
                                            ? Color.black.opacity(0.88)
                                            : ControlModuleKind.calendar.accentColor
                                    )
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color.white)
                                    )
                                    .offset(x: 5, y: -4)
                            }
                        }
                    }
                }
            }
            .buttonStyle(ControlTilePressStyle())

        case .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .calendar,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: calendarManager.isMeetingActiveOrImminent,
                countBadge: calendarManager.todayScheduleCount > 0 ? calendarManager.todayScheduleCount : nil,
                activeSubtitle: subtitle,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.calendar.systemImage,
                iconColor: ControlModuleKind.calendar.accentColor,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Takvimi Aç",
                onExecute: onExecute
            ) {
                if let item = primaryItem {
                    HStack(spacing: 6) {
                        Button {
                            onExecute()
                        } label: {
                            HStack(spacing: 6) {
                                Capsule()
                                    .fill(item.calendarColor)
                                    .frame(width: 3, height: 22)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(item.formattedTimeRange)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.55))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 2)
                            }
                            .padding(.horizontal, 9)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(AppleSpaceHairlineSurface(shape: Capsule(style: .continuous)))
                        }
                        .buttonStyle(ControlTilePressStyle())

                        if item.hasConference {
                            Button {
                                if !isEditMode {
                                    calendarManager.openMeeting(for: item)
                                }
                            } label: {
                                Text("Katıl")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Color.black.opacity(0.88))
                                    .padding(.horizontal, 11)
                                    .frame(maxHeight: .infinity)
                                    .background(Capsule(style: .continuous).fill(Color(white: 0.96)))
                            }
                            .buttonStyle(ControlTilePressStyle())
                        }
                    }
                } else {
                    AppleControlToggleButton(
                        title: calendarManager.hasAccess ? "Bugün etkinlik yok" : "Takvim izni gerekli",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let secondaryItem = primaryItem.flatMap { calendarManager.nextItem(after: $0) }
            let dayText = Self.dayFormatter.string(from: Date())

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.calendar.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.calendar.systemImage,
                        iconColor: ControlModuleKind.calendar.accentColor,
                        title: "Takvim",
                        subtitle: calendarManager.todayScheduleCount > 0 ? "\(calendarManager.todayScheduleCount) planlı" : "Bugün boş",
                        isCompactWidth: isCompact,
                        helpText: "Takvimi Aç",
                        onExecute: onExecute
                    ) {
                        Text(dayText)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.75))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }

                    Spacer(minLength: 6)

                    if let item = primaryItem {
                        HStack(spacing: 6) {
                            Button {
                                onExecute()
                            } label: {
                                HStack(spacing: 7) {
                                    Capsule()
                                        .fill(item.calendarColor)
                                        .frame(width: 3, height: 26)

                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(secondaryItem != nil && isCompact ? item.formattedTimeRange : "\(item.formattedTimeRange) · \(item.statusBadgeText)")
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundColor(.white.opacity(0.52))
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 9)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    AppleSpaceHairlineSurface(
                                        shape: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                )
                            }
                            .buttonStyle(ControlTilePressStyle())

                            if item.hasConference && !isCompact {
                                Button {
                                    if !isEditMode {
                                        calendarManager.openMeeting(for: item)
                                    }
                                } label: {
                                    Text("Katıl")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(Color.black.opacity(0.88))
                                        .padding(.horizontal, 12)
                                        .frame(height: 46)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(Color(white: 0.96))
                                        )
                                }
                                .buttonStyle(ControlTilePressStyle())
                            }
                        }
                    } else {
                        AppleControlToggleButton(
                            title: isCompact ? "Etkinlik yok" : "Bugün etkinlik yok",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

// MARK: - Live Reminders Card Tile

private struct RemindersTileContent: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var reminders: [CalendarEventItem] {
        calendarManager.todayReminders
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .reminders,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                countBadge: reminders.isEmpty ? nil : reminders.count,
                activeSubtitle: reminders.first?.title ?? "Anımsatıcı Yok",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.reminders.systemImage,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Hızlı Anımsatıcı Ekle",
                onExecute: onExecute
            ) {
                if let first = reminders.first {
                    HStack(spacing: 7) {
                        Button {
                            if !isEditMode {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                calendarManager.completeReminder(id: first.id)
                            }
                        } label: {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.42), lineWidth: 1.4)
                                .frame(width: 16, height: 16)
                                .padding(4)
                        }
                        .buttonStyle(ControlTilePressStyle())
                        .help("Tamamlandı olarak işaretle")

                        Button {
                            onExecute()
                        } label: {
                            HStack(spacing: 4) {
                                Text(first.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(first.isReminderOverdue ? "Gecikmiş" : first.formattedTimeRange)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(first.isReminderOverdue ? .orange : .white.opacity(0.5))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(ControlTilePressStyle())
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppleSpaceHairlineSurface(shape: Capsule(style: .continuous)))
                } else {
                    AppleControlToggleButton(
                        icon: "plus",
                        title: "Anımsatıcı Ekle",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let visible = Array(reminders.prefix(2))

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.reminders.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.reminders.systemImage,
                        title: "Anımsatıcılar",
                        subtitle: reminders.isEmpty ? "Tümü tamam" : "\(reminders.count) bekliyor",
                        trailingIcon: "plus",
                        isCompactWidth: isCompact,
                        helpText: "Hızlı Anımsatıcı Ekle",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if visible.isEmpty {
                        AppleControlToggleButton(
                            icon: "plus",
                            title: isCompact ? "Ekle" : "Bugün anımsatıcı yok",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(visible) { reminder in
                                HStack(spacing: 6) {
                                    Button {
                                        if !isEditMode {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                            calendarManager.completeReminder(id: reminder.id)
                                        }
                                    } label: {
                                        Circle()
                                            .strokeBorder(
                                                reminder.isReminderOverdue ? Color.orange : Color.white.opacity(0.40),
                                                lineWidth: 1.4
                                            )
                                            .frame(width: 14, height: 14)
                                    }
                                    .buttonStyle(ControlTilePressStyle())
                                    .help("Tamamlandı olarak işaretle")

                                    Button {
                                        onExecute()
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(reminder.title)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundColor(.white.opacity(0.88))
                                                .lineLimit(1)
                                            Spacer(minLength: 0)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(ControlTilePressStyle())
                                }
                                .padding(.horizontal, 9)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(
                                    AppleSpaceHairlineSurface(
                                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

// MARK: - Keep Awake (Caffeinate) Tile

private struct KeepAwakeTileContent: View {
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private let durations: [(minutes: Int?, label: String)] = [
        (30, "30d"),
        (60, "1s"),
        (120, "2s"),
        (nil, "∞")
    ]

    @ViewBuilder
    private var liveStatusText: some View {
        if keepAwake.expiresAt != nil {
            TimelineView(.periodic(from: .now, by: 30.0)) { context in
                Text(keepAwake.statusSubtitle(at: context.date))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
            }
        } else {
            Text(keepAwake.statusSubtitle())
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.45))
                .lineLimit(1)
        }
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .keepAwake,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: keepAwake.isActive,
                activeSubtitle: keepAwake.statusSubtitle(),
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.keepAwake.systemImage,
                isLauncherActive: keepAwake.isActive,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: keepAwake.isActive ? "Uyanık Tutmayı Kapat" : "Uyanık Tutmayı Aç",
                onExecute: onExecute
            ) {
                HStack(spacing: gridSize == .w4h1 ? 6 : 5) {
                    ForEach(durations, id: \.label) { entry in
                        let isSelectedOption = keepAwake.isActive && keepAwake.selectedDurationMinutes == entry.minutes
                        AppleControlToggleButton(
                            title: entry.label,
                            isActive: isSelectedOption,
                            shape: Capsule(style: .continuous),
                            fontSize: gridSize == .w4h1 ? 13 : 12,
                            helpText: entry.minutes == nil ? "Süresiz uyanık tut" : "\(entry.label) uyanık tut"
                        ) {
                            if !isEditMode {
                                keepAwake.selectDuration(entry.minutes)
                            }
                        }
                    }
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.keepAwake.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        onExecute()
                    } label: {
                        HStack(alignment: isCompact ? .center : .top, spacing: 0) {
                            VStack(alignment: .leading, spacing: 1.5) {
                                HStack(spacing: 5) {
                                    Image(systemName: ControlModuleKind.keepAwake.systemImage)
                                        .font(.system(size: isCompact ? 10.5 : 11.5, weight: .semibold))
                                        .foregroundColor(
                                            keepAwake.isActive
                                                ? .white
                                                : .white.opacity(0.78)
                                        )
                                    Text("Uyanık Tut")
                                        .font(.system(size: isCompact ? 10.5 : 12, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }

                                if !isCompact {
                                    liveStatusText
                                }
                            }
                            Spacer(minLength: 4)
                            if keepAwake.isActive {
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 6, height: 6)
                                    .padding(.top, isCompact ? 0 : 4)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ControlTilePressStyle())

                    Spacer(minLength: isCompact ? 8 : 10)

                    if isCompact {
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(durations.prefix(2), id: \.label) { entry in
                                    let isSelectedOption = keepAwake.isActive && keepAwake.selectedDurationMinutes == entry.minutes
                                    AppleControlToggleButton(
                                        title: entry.label,
                                        isActive: isSelectedOption,
                                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                        fontSize: 12.5
                                    ) {
                                        if !isEditMode {
                                            keepAwake.selectDuration(entry.minutes)
                                        }
                                    }
                                }
                            }
                            HStack(spacing: 6) {
                                ForEach(durations.suffix(2), id: \.label) { entry in
                                    let isSelectedOption = keepAwake.isActive && keepAwake.selectedDurationMinutes == entry.minutes
                                    AppleControlToggleButton(
                                        title: entry.label,
                                        isActive: isSelectedOption,
                                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                        fontSize: 12.5
                                    ) {
                                        if !isEditMode {
                                            keepAwake.selectDuration(entry.minutes)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        HStack(spacing: 6) {
                            ForEach(durations, id: \.label) { entry in
                                let isSelectedOption = keepAwake.isActive && keepAwake.selectedDurationMinutes == entry.minutes
                                AppleControlToggleButton(
                                    title: entry.label,
                                    isActive: isSelectedOption,
                                    shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                    fontSize: 13.5
                                ) {
                                    if !isEditMode {
                                        keepAwake.selectDuration(entry.minutes)
                                    }
                                }
                            }
                        }
                        .frame(height: 46)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

// MARK: - Mic Mute Tile

private struct MicMuteTileContent: View {
    @ObservedObject private var audioManager = AudioDeviceManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .micMute,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: audioManager.isInputMuted,
            activeBadgeText: audioManager.isInputMuted ? "Sessizde" : "Açık",
            activeSubtitle: audioManager.isInputMuted
                ? "Mikrofon Sessizde"
                : (audioManager.currentDefaultInputDevice?.name ?? "Mikrofon Açık"),
            iconOverride: audioManager.isInputMuted ? "mic.slash.fill" : "mic.fill",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

// MARK: - Appearance (Dark Mode & Night Shift) Tile

private struct AppearanceTileContent: View {
    @ObservedObject private var appearance = AppearanceControlManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        Group {
            switch gridSize {
            case .w1h1, .w2h1, .w1h2:
                StandardSymbolTileScaffold(
                    kind: .appearance,
                    gridSize: gridSize,
                    cellSize: cellSize,
                    isActive: appearance.isDarkMode,
                    activeSubtitle: appearance.isDarkMode ? "Koyu Mod" : "Açık Mod",
                    iconOverride: appearance.isDarkMode ? "moon.fill" : "sun.max.fill",
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing,
                    onExecute: onExecute
                )

            case .w3h1, .w4h1:
                ZStack {
                    ControlCenterGlassLensSurface(
                        gridSize: gridSize,
                        cellSize: cellSize,
                        accentColor: .white,
                        isActive: false,
                        isHovered: isHovered,
                        isPressed: isPressed,
                        isSelected: isSelected,
                        isDraggingOrResizing: isDraggingOrResizing
                    )

                    HStack(spacing: gridSize == .w4h1 ? 8 : 6) {
                        AppleControlToggleButton(
                            icon: appearance.isDarkMode ? "moon.fill" : "sun.max.fill",
                            title: appearance.isDarkMode ? "Koyu Mod" : "Açık Mod",
                            isActive: appearance.isDarkMode,
                            shape: Capsule(style: .continuous),
                            fontSize: gridSize == .w4h1 ? 12 : 11
                        ) {
                            if !isEditMode {
                                appearance.toggleDarkMode()
                            }
                        }

                        AppleControlToggleButton(
                            icon: "sun.horizon.fill",
                            title: "Night Shift",
                            isActive: appearance.isNightShiftEnabled,
                            shape: Capsule(style: .continuous),
                            fontSize: gridSize == .w4h1 ? 12 : 11
                        ) {
                            if !isEditMode {
                                appearance.toggleNightShift()
                            }
                        }
                    }
                    .frame(height: 40)
                    .padding(.horizontal, 8)
                }

            case .w2h2, .w3h2, .w4h2:
                let isCompact = (gridSize == .w2h2)
                ZStack {
                    ControlCenterGlassLensSurface(
                        gridSize: gridSize,
                        cellSize: cellSize,
                        accentColor: ControlModuleKind.appearance.accentColor,
                        isActive: false,
                        isHovered: isHovered,
                        isPressed: isPressed,
                        isSelected: isSelected,
                        isDraggingOrResizing: isDraggingOrResizing
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        AppleTileCardHeader(
                            icon: "circle.lefthalf.filled",
                            title: "Görünüm",
                            subtitle: appearance.isDarkMode ? "Koyu Mod Açık" : "Açık Mod",
                            isCompactWidth: isCompact,
                            helpText: "Görünüm Modunu Değiştir",
                            onExecute: onExecute
                        )

                        Spacer(minLength: isCompact ? 8 : 10)

                        HStack(spacing: 6) {
                            AppleControlToggleButton(
                                icon: appearance.isDarkMode ? "moon.fill" : "sun.max.fill",
                                title: isCompact ? "Koyu" : "Koyu Mod",
                                isActive: appearance.isDarkMode,
                                shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                fontSize: isCompact ? 10.5 : 11.5
                            ) {
                                if !isEditMode {
                                    appearance.toggleDarkMode()
                                }
                            }

                            AppleControlToggleButton(
                                icon: "sun.horizon.fill",
                                title: isCompact ? "Shift" : "Night Shift",
                                isActive: appearance.isNightShiftEnabled,
                                shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                fontSize: isCompact ? 10.5 : 11.5
                            ) {
                                if !isEditMode {
                                    appearance.toggleNightShift()
                                }
                            }
                        }
                        .frame(height: 46)
                    }
                    .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
                }
            }
        }
        .onAppear {
            appearance.refreshState()
        }
    }
}

// MARK: - Live Downloads Tile

private struct DownloadsTileContent: View {
    @ObservedObject var downloadObserver: DownloadObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var activeDownloads: [DownloadItem] {
        downloadObserver.activeDownloads
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            let first = activeDownloads.first
            let pctText = first.map { "%\(Int(round($0.progress * 100)))" }
            StandardSymbolTileScaffold(
                kind: .downloads,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: !activeDownloads.isEmpty,
                countBadge: activeDownloads.isEmpty ? nil : activeDownloads.count,
                activeBadgeText: pctText,
                activeSubtitle: first.map { "\($0.filename) · %\(Int(round($0.progress * 100)))" } ?? "İndirme Yok",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.downloads.systemImage,
                isLauncherActive: !activeDownloads.isEmpty,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "İndirilenler Klasörünü Aç",
                onExecute: onExecute
            ) {
                if let active = activeDownloads.first {
                    let progress = min(max(active.progress, 0.0), 1.0)
                    let pct = Int(round(progress * 100))
                    Button {
                        onExecute()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: DownloadProgressView.fileIcon(for: active.filename))
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(active.filename)
                                    .font(.system(size: 11, weight: .semibold))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text("%\(pct)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.72))
                            }
                            .foregroundColor(.white)

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.14))
                                    Capsule()
                                        .fill(Color(white: 0.96))
                                        .frame(width: max(4, geo.size.width * progress))
                                }
                            }
                            .frame(height: 3)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppleSpaceHairlineSurface(shape: Capsule(style: .continuous)))
                    }
                    .buttonStyle(ControlTilePressStyle())
                } else {
                    AppleControlToggleButton(
                        title: "Aktif indirme yok",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.downloads.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.downloads.systemImage,
                        title: "İndirmeler",
                        subtitle: activeDownloads.isEmpty ? "Klasörü aç" : "\(activeDownloads.count) aktif indirme",
                        isCompactWidth: isCompact,
                        helpText: "İndirilenler Klasörünü Aç",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if let active = activeDownloads.first {
                        let progress = min(max(active.progress, 0.0), 1.0)
                        let pct = Int(round(progress * 100))
                        Button {
                            onExecute()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 5) {
                                    Image(systemName: DownloadProgressView.fileIcon(for: active.filename))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.85))
                                    Text(active.filename)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("%\(pct)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundColor(.white.opacity(0.82))
                                }

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.14))
                                        Capsule()
                                            .fill(Color(white: 0.96))
                                            .frame(width: max(4, geo.size.width * progress))
                                    }
                                }
                                .frame(height: 3.5)

                                if !isCompact {
                                    Text(DownloadObserver.formatSpeed(active.speedBytesPerSec))
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.48))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                AppleSpaceHairlineSurface(
                                    shape: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                            )
                        }
                        .buttonStyle(ControlTilePressStyle())
                    } else {
                        AppleControlToggleButton(
                            icon: "folder.fill",
                            title: isCompact ? "Klasörü Aç" : "Aktif indirme yok",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

// MARK: - Shortcuts Launcher Tile

private struct ShortcutsHeaderCustomizeButton: View {
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(isHovered ? 0.96 : 0.64))
                .frame(width: 20, height: 20)
                .background(
                    Circle()
                        .fill(Color.white.opacity(isHovered ? 0.15 : 0.06))
                )
        }
        .buttonStyle(ControlTilePressStyle())
        .help(helpText)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

private struct ShortcutsTileContent: View {
    @ObservedObject private var shortcutsManager = ShortcutsWidgetManager.shared
    let item: ControlCenterItem
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void
    var onCustomize: (() -> Void)? = nil

    private var resolvedNames: [String] {
        item.resolvedShortcutNames(from: shortcutsManager.shortcutNames, for: gridSize)
    }

    private var subtitle: String {
        if let running = shortcutsManager.runningShortcuts.first {
            return "\(running)..."
        }
        if shortcutsManager.isLoading && resolvedNames.isEmpty {
            return "Yükleniyor..."
        }
        if resolvedNames.isEmpty {
            return "Kestirmeler'i Aç"
        }
        if item.hasCustomPinnedShortcuts {
            return "Özel · \(resolvedNames.count) Kestirme"
        }
        return "\(shortcutsManager.shortcutNames.count) Kestirme"
    }

    private func shortcutButton<S: InsettableShape>(name: String, shape: S, fontSize: CGFloat) -> some View {
        let isRunning = shortcutsManager.isRunning(name)
        let isDone = (shortcutsManager.lastCompletedShortcut == name)
        return AppleControlToggleButton(
            icon: isDone ? "checkmark" : (isRunning ? "hourglass" : "play.fill"),
            title: name,
            isActive: isRunning || isDone,
            shape: shape,
            fontSize: fontSize,
            helpText: "\(name) kestirmesini çalıştır"
        ) {
            if !isEditMode {
                shortcutsManager.runShortcut(name)
            }
        }
    }

    var body: some View {
        Group {
            switch gridSize {
            case .w1h1, .w2h1, .w1h2:
                let pinned = item.pinnedShortcuts?.first
                StandardSymbolTileScaffold(
                    kind: .shortcuts,
                    gridSize: gridSize,
                    cellSize: cellSize,
                    isActive: pinned.map {
                        shortcutsManager.isRunning($0) || shortcutsManager.lastCompletedShortcut == $0
                    } ?? shortcutsManager.hasRunningShortcut,
                    activeSubtitle: pinned.map {
                        shortcutsManager.isRunning($0) ? "Çalıştırılıyor..." : $0
                    } ?? subtitle,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing,
                    onExecute: {
                        if let pinned {
                            if !isEditMode {
                                shortcutsManager.runShortcut(pinned)
                            }
                        } else {
                            onExecute()
                        }
                    }
                )

            case .w3h1, .w4h1:
                let visible = resolvedNames
                AppleHorizontalBarShell(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    icon: ControlModuleKind.shortcuts.systemImage,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing,
                    helpText: "Kestirmeler Uygulamasını Aç",
                    onExecute: onExecute
                ) {
                    if visible.isEmpty {
                        AppleControlToggleButton(
                            icon: "square.stack.3d.up.fill",
                            title: shortcutsManager.isLoading ? "Yükleniyor..." : "Kestirmeler'i Aç",
                            isActive: false,
                            shape: Capsule(style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                    } else {
                        HStack(spacing: gridSize == .w4h1 ? 6 : 5) {
                            ForEach(visible, id: \.self) { name in
                                shortcutButton(
                                    name: name,
                                    shape: Capsule(style: .continuous),
                                    fontSize: 11.5
                                )
                            }
                        }
                    }
                }

            case .w2h2, .w3h2, .w4h2:
                let isCompact = (gridSize == .w2h2)
                let cols = isCompact ? 2 : 3
                let visible = resolvedNames

                ZStack {
                    ControlCenterGlassLensSurface(
                        gridSize: gridSize,
                        cellSize: cellSize,
                        accentColor: ControlModuleKind.shortcuts.accentColor,
                        isActive: false,
                        isHovered: isHovered,
                        isPressed: isPressed,
                        isSelected: isSelected,
                        isDraggingOrResizing: isDraggingOrResizing
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        AppleTileCardHeader(
                            icon: ControlModuleKind.shortcuts.systemImage,
                            title: "Kestirmeler",
                            subtitle: subtitle,
                            isCompactWidth: isCompact,
                            helpText: "Kestirmeler Uygulamasını Aç",
                            onExecute: onExecute
                        ) {
                            if let onCustomize {
                                ShortcutsHeaderCustomizeButton(helpText: "Gösterilecek kestirmeleri seç") {
                                    if !isEditMode {
                                        onCustomize()
                                    }
                                }
                            }
                        }

                        Spacer(minLength: 6)

                        if visible.isEmpty {
                            AppleControlToggleButton(
                                icon: "square.stack.3d.up.fill",
                                title: shortcutsManager.isLoading ? "Yükleniyor..." : (isCompact ? "Aç" : "Kestirmeler'i Aç"),
                                isActive: false,
                                shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                fontSize: 11.5,
                                action: onExecute
                            )
                            .frame(height: 46)
                        } else if visible.count <= cols {
                            HStack(spacing: 6) {
                                ForEach(visible, id: \.self) { name in
                                    shortcutButton(
                                        name: name,
                                        shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                        fontSize: 11.0
                                    )
                                }
                            }
                            .frame(height: 46)
                        } else {
                            let topCount = Int(ceil(Double(visible.count) / 2.0))
                            let top = Array(visible.prefix(topCount))
                            let bottom = Array(visible.dropFirst(topCount))

                            VStack(spacing: 6) {
                                HStack(spacing: 6) {
                                    ForEach(top, id: \.self) { name in
                                        shortcutButton(
                                            name: name,
                                            shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                            fontSize: 10.5
                                        )
                                    }
                                }
                                HStack(spacing: 6) {
                                    ForEach(bottom, id: \.self) { name in
                                        shortcutButton(
                                            name: name,
                                            shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                            fontSize: 10.5
                                        )
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
                }
            }
        }
        .onAppear {
            shortcutsManager.loadShortcutsIfNeeded()
        }
    }
}

private struct ShelfTileContent: View {
    @ObservedObject private var shelfManager = ShelfManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var count: Int { shelfManager.items.count }

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .shelf,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: count > 0,
            countBadge: count > 0 ? count : nil,
            activeSubtitle: shelfManager.items.first?.name ?? "Dosya Bırak",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

private struct EjectTileContent: View {
    @ObservedObject private var driveManager = ExternalDriveManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var count: Int { driveManager.mountedDrives.count }

    var body: some View {
        StandardSymbolTileScaffold(
            kind: .eject,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: count > 0,
            countBadge: count > 0 ? count : nil,
            activeSubtitle: driveManager.mountedDrives.first?.name ?? "Bağlı Disk Yok",
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

// MARK: - Spaces Live Multi-Size Tile

private struct SpacesTileContent: View {
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let viewModel: NotchViewModel
    let onExecute: () -> Void

    @State private var spaces: [DesktopSpace] = []
    @State private var isHeaderHovered: Bool = false

    private var currentSpaceSubtitle: String {
        guard !spaces.isEmpty else { return "Alanları Yönet" }
        if let current = spaces.first(where: { $0.isCurrent }) {
            return "\(current.name) · \(spaces.count) Alan"
        }
        return "\(spaces.count) Alan"
    }

    private func visibleSpacesSlice(maxCount: Int) -> (items: [DesktopSpace], hasOverflow: Bool) {
        guard spaces.count > maxCount, maxCount > 0 else {
            return (spaces, false)
        }
        let currentIndex = spaces.firstIndex(where: { $0.isCurrent }) ?? 0
        let idealStart = currentIndex - (maxCount / 2)
        let clampedStart = max(0, min(spaces.count - maxCount, idealStart))
        return (Array(spaces[clampedStart..<(clampedStart + maxCount)]), true)
    }

    var body: some View {
        Group {
            if gridSize == .w2h2 || gridSize == .w3h2 || gridSize == .w4h2 {
                multiRowSpacesCard
            } else if gridSize == .w4h1 || gridSize == .w3h1 {
                horizontalCapsuleSpacesBar
            } else {
                StandardSymbolTileScaffold(
                    kind: .spaces,
                    gridSize: gridSize,
                    cellSize: cellSize,
                    isActive: false,
                    activeSubtitle: spaces.first(where: { $0.isCurrent })?.name ?? "Alanları Listele",
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing,
                    onExecute: onExecute
                )
            }
        }
        .onAppear {
            refreshSpaces()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)) { _ in
            refreshSpaces()
        }
    }

    // MARK: - 2-Row Card Layout (2x2 / 3x2 / 4x2)

    private var multiRowSpacesCard: some View {
        let isCompactWidth = (gridSize == .w2h2)
        let maxVisible = gridSize == .w4h2 ? 8 : (gridSize == .w3h2 ? 6 : 4)
        let maxSingleRow = isCompactWidth ? 2 : 4
        let slice = visibleSpacesSlice(maxCount: maxVisible)
        let isSingleRow = slice.items.isEmpty || slice.items.count <= maxSingleRow

        return ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: ControlModuleKind.spaces.accentColor,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            VStack(alignment: .leading, spacing: 0) {
                Button {
                    onExecute()
                } label: {
                    HStack(alignment: isSingleRow && !isCompactWidth ? .top : .center, spacing: 0) {
                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 5) {
                                Image(systemName: ControlModuleKind.spaces.systemImage)
                                    .font(.system(size: isCompactWidth ? 10.5 : 11.5, weight: .semibold))
                                    .foregroundColor(.white.opacity(isHeaderHovered ? 0.96 : 0.78))

                                Text("Masaüstüler")
                                    .font(.system(size: isCompactWidth ? 10.5 : 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }

                            if !isCompactWidth && isSingleRow {
                                Text(currentSpaceSubtitle)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.white.opacity(0.45))
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(isHeaderHovered ? 0.78 : 0.36))
                            .padding(.top, isSingleRow && !isCompactWidth ? 2 : 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(ControlTilePressStyle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isHeaderHovered = hovering
                    }
                }
                .help("Tüm masaüstüleri ve ekranları aç")

                if slice.items.isEmpty {
                    Spacer(minLength: 8)

                    Button {
                        onExecute()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.rectangle.on.rectangle")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Alanları Aç")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(0.84))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            AppleSpaceHairlineSurface(
                                shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                isHovered: false
                            )
                        )
                    }
                    .buttonStyle(ControlTilePressStyle())
                } else if isSingleRow {
                    Spacer(minLength: 10)

                    HStack(spacing: gridSize == .w4h2 ? 8 : 6) {
                        ForEach(slice.items) { space in
                            AppleSpaceButton(
                                space: space,
                                shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                fontSize: 15.0
                            ) {
                                switchSpace(space)
                            }
                        }
                    }
                    .frame(height: 46)
                } else {
                    Spacer(minLength: 8)

                    let firstRowCount = Int(ceil(Double(slice.items.count) / 2.0))
                    let topRow = Array(slice.items.prefix(firstRowCount))
                    let bottomRow = Array(slice.items.dropFirst(firstRowCount))

                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            ForEach(topRow) { space in
                                AppleSpaceButton(
                                    space: space,
                                    shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                    fontSize: 13.0
                                ) {
                                    switchSpace(space)
                                }
                            }
                        }

                        HStack(spacing: 6) {
                            ForEach(bottomRow) { space in
                                AppleSpaceButton(
                                    space: space,
                                    shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                    fontSize: 13.0
                                ) {
                                    switchSpace(space)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
        }
    }

    // MARK: - 1-Row Horizontal Direct Switcher Capsule (4x1 / 3x1)

    private var horizontalCapsuleSpacesBar: some View {
        let isWide4 = (gridSize == .w4h1)
        let maxSlots = isWide4 ? 5 : 4
        let showsOverflowChevron = spaces.count > maxSlots
        let visibleSlice = visibleSpacesSlice(maxCount: showsOverflowChevron ? (maxSlots - 1) : maxSlots)

        return ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: ControlModuleKind.spaces.accentColor,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            HStack(spacing: isWide4 ? 8 : 6) {
                Button {
                    onExecute()
                } label: {
                    Image(systemName: ControlModuleKind.spaces.systemImage)
                        .font(.system(size: isWide4 ? 14.5 : 13.5, weight: .semibold))
                        .foregroundColor(.white.opacity(isHeaderHovered ? 0.98 : 0.72))
                        .frame(width: isWide4 ? 34 : 28, height: 40)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(isHeaderHovered ? 0.10 : 0.0))
                        )
                }
                .buttonStyle(ControlTilePressStyle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isHeaderHovered = hovering
                    }
                }
                .help("Masaüstüleri ve Mission Control'ü Aç")

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 1, height: 18)

                if spaces.isEmpty {
                    Button {
                        onExecute()
                    } label: {
                        Text("Masaüstüler")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.84))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(
                                AppleSpaceHairlineSurface(
                                    shape: Capsule(style: .continuous),
                                    isHovered: false
                                )
                            )
                    }
                    .buttonStyle(ControlTilePressStyle())
                } else {
                    HStack(spacing: isWide4 ? 6 : 5) {
                        ForEach(visibleSlice.items) { space in
                            AppleSpaceButton(
                                space: space,
                                shape: Capsule(style: .continuous),
                                fontSize: isWide4 ? 14.5 : 13.5
                            ) {
                                switchSpace(space)
                            }
                        }

                        if showsOverflowChevron {
                            Button {
                                onExecute()
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.72))
                                    .frame(width: 28, height: 40)
                                    .background(
                                        AppleSpaceHairlineSurface(
                                            shape: Capsule(style: .continuous),
                                            isHovered: false
                                        )
                                    )
                            }
                            .buttonStyle(ControlTilePressStyle())
                            .help("Tüm alanları gör (\(spaces.count))")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private func refreshSpaces() {
        let screen = ScreenHelper.screen(containing: NSEvent.mouseLocation) ?? ScreenHelper.targetScreen
        let meta = SkyLightSpaceBridge.shared.displayMetadataSnapshot(for: screen)
        DispatchQueue.global(qos: .userInitiated).async {
            let groups = SkyLightSpaceBridge.shared.fetchAllSpaceGroups(
                targetUUID: meta.targetUUID,
                displayNames: meta.displayNames
            )
            let nextSpaces = groups.first(where: { $0.isTargetDisplay })?.spaces ?? groups.first?.spaces ?? []
            DispatchQueue.main.async {
                if self.spaces != nextSpaces {
                    self.spaces = nextSpaces
                }
            }
        }
    }

    private func switchSpace(_ space: DesktopSpace) {
        guard !isEditMode else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        if space.isCurrent {
            viewModel.collapseToIdleOrCompact()
            return
        }
        let all = spaces
        viewModel.collapseToIdleOrCompact()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            SkyLightSpaceBridge.shared.switchToSpaceSafely(targetSpace: space, allSpaces: all)
        }
    }
}

private struct AppleSpaceHairlineSurface<ShapeType: InsettableShape>: View {
    let shape: ShapeType
    var isHovered: Bool = false

    var body: some View {
        shape
            .fill(Color.white.opacity(isHovered ? 0.14 : 0.075))
            .overlay(
                shape
                    .strokeBorder(
                        Color.white.opacity(isHovered ? 0.15 : 0.06),
                        lineWidth: 0.5
                    )
            )
    }
}

private struct AppleSpaceButton<ShapeType: InsettableShape>: View {
    let space: DesktopSpace
    let shape: ShapeType
    let fontSize: CGFloat
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Group {
                if space.isFullscreenApp {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: max(10.0, fontSize - 2.5), weight: space.isCurrent ? .bold : .semibold))
                } else {
                    Text("\(space.index)")
                        .font(.system(size: fontSize, weight: space.isCurrent ? .bold : .semibold, design: .rounded))
                }
            }
            .foregroundColor(
                space.isCurrent
                    ? Color.black.opacity(0.88)
                    : Color.white.opacity(isHovered ? 0.96 : 0.72)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                Group {
                    if space.isCurrent {
                        shape.fill(Color(white: isHovered ? 1.0 : 0.96))
                    } else {
                        AppleSpaceHairlineSurface(shape: shape, isHovered: isHovered)
                    }
                }
            )
        }
        .buttonStyle(ControlTilePressStyle())
        .help(space.isCurrent ? "Şu an \(space.name)" : "\(space.name) masaüstüne geç")
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Generic & Reusable Symbol Tile Scaffold

private struct GenericUtilityTileContent: View {
    let kind: ControlModuleKind
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: kind,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: false,
            activeSubtitle: kind.subtitle,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

private struct StandardSymbolTileScaffold: View {
    let kind: ControlModuleKind
    let gridSize: ControlGridSize
    let cellSize: CGFloat
    var isActive: Bool = false
    var countBadge: Int? = nil
    var activeBadgeText: String? = nil
    var activeSubtitle: String? = nil
    var compactCenterText: String? = nil
    var iconOverride: String? = nil
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    @ObservedObject private var manager = ControlCenterManager.shared

    private var iconName: String {
        iconOverride ?? kind.systemImage
    }

    var body: some View {
        Button {
            onExecute()
        } label: {
            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: kind.accentColor,
                    isActive: isActive,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing,
                    usesSolidActiveFill: false,
                    usesVibrantAccentFill: (gridSize == .w1h1 || gridSize == .w1h2),
                    useBlackIconBackground: manager.useBlackIconBackgrounds
                )

                switch gridSize {
                case .w1h1, .w1h2:
                    w1h1Content
                case .w2h1, .w3h1, .w4h1:
                    horizontalBannerContent
                case .w2h2, .w3h2, .w4h2:
                    w2h2CardContent
                }
            }
        }
        .buttonStyle(ControlTilePressStyle())
    }

    private var w1h1Content: some View {
        ZStack(alignment: .topTrailing) {
            if let compactCenterText {
                VStack(spacing: 1) {
                    Image(systemName: iconName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Text(compactCenterText)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 4)
            } else {
                Image(systemName: iconName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
            }

            if let countBadge, countBadge > 0 {
                Text("\(min(countBadge, 99))")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundColor(Color.black.opacity(0.88))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white)
                    )
                    .offset(x: 9, y: -9)
            }
        }
    }

    private var horizontalBannerContent: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(manager.useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
                    .frame(width: 34, height: 34)

                Image(systemName: iconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(activeBadgeText ?? activeSubtitle ?? kind.subtitle)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.white.opacity(isActive ? 0.85 : 0.54))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if let countBadge, countBadge > 0 {
                Text("\(countBadge)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
        }
        .padding(.horizontal, 11)
    }

    private var w2h2CardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(manager.useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 36, height: 36)

                    Image(systemName: iconName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }

                Spacer()

                if let countBadge, countBadge > 0 {
                    Text("\(countBadge)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
            }

            Spacer(minLength: 6)

            Text(kind.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)

            Text(activeBadgeText ?? activeSubtitle ?? kind.subtitle)
                .font(.system(size: 10.5, weight: .regular))
                .foregroundColor(.white.opacity(isActive ? 0.85 : 0.54))
                .lineLimit(2)
                .padding(.top, 1.5)
        }
        .padding(12)
    }
}

private struct ControlTilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
