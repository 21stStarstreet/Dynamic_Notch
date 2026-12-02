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

private struct ControlCenterBlackIconBackgroundsKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var controlCenterUseBlackIconBackgrounds: Bool {
        get { self[ControlCenterBlackIconBackgroundsKey.self] }
        set { self[ControlCenterBlackIconBackgroundsKey.self] = newValue }
    }
}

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
