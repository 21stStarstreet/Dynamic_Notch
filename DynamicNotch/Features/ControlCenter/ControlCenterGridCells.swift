//
//  ControlCenterGridCells.swift
//  DynamicNotch
//
//  Edit mode empty slot guides canvas, isolated per-tile grid cell, and toolbar icon button.
//

import SwiftUI
import AppKit

// MARK: - Edit Mode Slot Guides (Single Canvas Draw Pass)

struct ControlCenterEmptySlotGuidesCanvas: View, Equatable {
    let rows: Int
    let cols: Int
    let cellSize: CGFloat
    let gridSpacing: CGFloat

    var body: some View {
        Canvas { context, _ in
            let dashStyle = StrokeStyle(lineWidth: 0.75, dash: [3, 3])
            let fillColor = Color.white.opacity(0.035)
            let strokeColor = Color.white.opacity(0.11)
            for row in 0..<rows {
                for col in 0..<cols {
                    let frame = ControlGridLayoutEngine.itemFrame(
                        col: col,
                        row: row,
                        colSpan: 1,
                        rowSpan: 1,
                        cellSize: cellSize,
                        spacing: gridSpacing
                    )
                    let path = Path(ellipseIn: frame)
                    context.fill(path, with: .color(fillColor))
                    context.stroke(path, with: .color(strokeColor), style: dashStyle)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Isolated Per-Tile Grid Cell (Prevents Grid-Wide Hover Re-Diffs)

struct ControlCenterGridTileCell<ContextMenuContent: View>: View {
    let item: ControlCenterItem
    let previewItem: ControlCenterItem?
    let index: Int
    let metrics: QuickActionMenuMetrics
    let viewModel: NotchViewModel
    let manager: ControlCenterManager
    let isEditMode: Bool
    let isSelected: Bool
    let isManagerDraggingOrResizing: Bool
    let isOtherGestureActive: Bool
    let occupiedColumnCount: Int
    let occupiedRowCount: Int
    let enteredEditModeAt: Date
    let activeDrag: ControlCenterGridView.ActiveDragState?
    let activeResize: ControlCenterGridView.ActiveResizeState?
    let canStartDrag: Bool
    let canStartResize: Bool
    let onSliderDragStateChanged: (Bool) -> Void
    let onOpenCompactSliderPopup: (ControlCenterItem, CGRect) -> Void
    let onEditConnectivityCluster: (() -> Void)?
    let onEditShortcuts: (() -> Void)?
    let onEnterEditMode: () -> Void
    let onDragChanged: (_ snappedCol: Int, _ snappedRow: Int, _ translation: CGSize) -> Void
    let onDragEnded: () -> Void
    let onResizeChanged: (_ proposedW: CGFloat, _ proposedH: CGFloat, _ translation: CGSize) -> Void
    let onResizeEnded: () -> Void
    @ViewBuilder let contextMenuBuilder: () -> ContextMenuContent

    @State private var isHovered: Bool = false

    var body: some View {
        let gestureBaseFrame = ControlGridLayoutEngine.itemFrame(
            for: item,
            cellSize: metrics.cellSize,
            spacing: metrics.gridSpacing
        )
        let layoutItem = previewItem ?? item
        let layoutFrame = ControlGridLayoutEngine.itemFrame(
            for: layoutItem,
            cellSize: metrics.cellSize,
            spacing: metrics.gridSpacing
        )

        let isDraggingThis = (activeDrag != nil)
        let isResizingThis = (activeResize != nil)
        let isAnyGestureActiveOnTile = isDraggingThis || isResizingThis

        let displayGridSize = activeResize?.snappedSize ?? item.gridSize

        let displaySize: CGSize = {
            if let resize = activeResize {
                let rawW = gestureBaseFrame.width + resize.translation.width
                let rawH = gestureBaseFrame.height + resize.translation.height
                let minDim = metrics.cellSize - 6.0
                let maxSupportedCols = item.kind.supportedSizes.map(\.colSpan).max() ?? item.colSpan
                let maxSupportedRows = item.kind.supportedSizes.map(\.rowSpan).max() ?? item.rowSpan
                let maxSpanW = ControlGridLayoutEngine.itemFrame(
                    col: 0, row: 0, colSpan: maxSupportedCols, rowSpan: 1,
                    cellSize: metrics.cellSize, spacing: metrics.gridSpacing
                ).width + 18.0
                let maxSpanH = ControlGridLayoutEngine.itemFrame(
                    col: 0, row: 0, colSpan: 1, rowSpan: maxSupportedRows,
                    cellSize: metrics.cellSize, spacing: metrics.gridSpacing
                ).height + 18.0
                let maxW = min(metrics.gridWidth - layoutFrame.minX + 14.0, maxSpanW)
                let maxH = min(metrics.gridContentHeight - layoutFrame.minY + 14.0, maxSpanH)
                return CGSize(
                    width: max(minDim, min(maxW, rawW)),
                    height: max(minDim, min(maxH, rawH))
                )
            }
            return layoutFrame.size
        }()

        let displayOffset: CGSize = {
            if let drag = activeDrag {
                return CGSize(
                    width: gestureBaseFrame.minX + drag.translation.width,
                    height: gestureBaseFrame.minY + drag.translation.height
                )
            }
            return CGSize(width: layoutFrame.minX, height: layoutFrame.minY)
        }()

        ZStack(alignment: .topLeading) {
            tileModuleContent(
                displayGridSize: displayGridSize,
                displaySize: displaySize,
                isAnyGestureActiveOnTile: isAnyGestureActiveOnTile,
                onExecute: {
                    if item.kind.isContinuousSlider && displayGridSize == .w1h1 {
                        let anchorRect = compactSliderAnchorRect(for: layoutFrame, displaySize: displaySize)
                        onOpenCompactSliderPopup(item, anchorRect)
                    } else {
                        manager.execute(kind: item.kind, viewModel: viewModel)
                    }
                }
            )
            .contentShape(LiquidGlassTileShape(gridSize: displayGridSize, cellSize: metrics.cellSize))
            .onTapGesture {
                if isEditMode {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    manager.selectedItemID = item.id
                }
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.45)
                    .onEnded { _ in
                        guard !isEditMode else { return }
                        onEnterEditMode()
                    }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named("ControlCenterGridSpace"))
                    .onChanged { value in
                        guard isEditMode, canStartDrag else { return }
                        let proposedOrigin = CGPoint(
                            x: gestureBaseFrame.minX + value.translation.width,
                            y: gestureBaseFrame.minY + value.translation.height
                        )
                        let target = ControlGridLayoutEngine.targetCoordinate(
                            forProposedOrigin: proposedOrigin,
                            colSpan: item.colSpan,
                            rowSpan: item.rowSpan,
                            maxCol: max(0, occupiedColumnCount - item.colSpan),
                            maxRow: max(0, occupiedRowCount - item.rowSpan),
                            cellSize: metrics.cellSize,
                            spacing: metrics.gridSpacing
                        )
                        onDragChanged(target.col, target.row, value.translation)
                    }
                    .onEnded { _ in
                        guard isDraggingThis else { return }
                        onDragEnded()
                    }
            )

            // Edit Mode Top-Left Remove ("-") Badge
            if isEditMode && !isAnyGestureActiveOnTile {
                ControlCenterRemoveBadge {
                    manager.removeItem(id: item.id)
                }
                .offset(x: -2, y: -2)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
                .zIndex(20)

                if let onEditConnectivityCluster {
                    ControlCenterEditClusterBadge(helpText: "Küme öğelerini düzenle") {
                        onEditConnectivityCluster()
                    }
                    .offset(x: displaySize.width - 22.0, y: -2)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .zIndex(22)
                } else if let onEditShortcuts {
                    ControlCenterEditClusterBadge(helpText: "Gösterilecek kestirmeleri seç") {
                        onEditShortcuts()
                    }
                    .offset(x: displaySize.width - 22.0, y: -2)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .zIndex(22)
                }
            }

            // Edit Mode Bottom-Right iOS 26 Curved Glass Resize Arc Handle
            if isEditMode && item.kind.supportedSizes.count > 1 {
                ControlCenterResizeArcHandle(
                    gridSize: displayGridSize,
                    cellSize: metrics.cellSize,
                    isResizing: isResizingThis
                )
                .highPriorityGesture(
                    DragGesture(minimumDistance: 2, coordinateSpace: .named("ControlCenterGridSpace"))
                        .onChanged { value in
                            guard isEditMode, canStartResize else { return }
                            let proposedW = max(metrics.cellSize, gestureBaseFrame.width + value.translation.width)
                            let proposedH = max(metrics.cellSize, gestureBaseFrame.height + value.translation.height)
                            onResizeChanged(proposedW, proposedH, value.translation)
                        }
                        .onEnded { _ in
                            guard isResizingThis else { return }
                            onResizeEnded()
                        }
                )
                .offset(x: displaySize.width - 24.0, y: displaySize.height - 24.0)
                .zIndex(25)
            }
        }
        .frame(width: displaySize.width, height: displaySize.height, alignment: .topLeading)
        .scaleEffect(isAnyGestureActiveOnTile ? 1.04 : 1.0)
        .controlCenterJiggle(
            isActive: isEditMode,
            isPaused: isOtherGestureActive || isManagerDraggingOrResizing,
            gridSize: displayGridSize,
            phaseSeed: index
        )
        .offset(x: displayOffset.width, y: displayOffset.height)
        .zIndex(isAnyGestureActiveOnTile ? 500 : (isSelected ? 40 : 10))
        .onHover { hovering in
            isHovered = hovering
        }
        .onDisappear {
            isHovered = false
        }
        .contextMenu {
            contextMenuBuilder()
        }
        .animation(
            isDraggingThis ? nil : .spring(response: 0.32, dampingFraction: 0.78),
            value: layoutFrame
        )
    }

    private func compactSliderAnchorRect(for layoutFrame: CGRect, displaySize: CGSize) -> CGRect {
        let isScrollable = metrics.needsVerticalScroll || metrics.needsHorizontalScroll
        let scrollEdgeBleed: CGFloat = isScrollable ? 3.0 : 0.0
        let toolbarTop = metrics.usesNotchLevelToolbar ? 0.0 : (metrics.topCutoutHeight + metrics.topClearanceBelowCutout)
        let toolbarH = metrics.usesNotchLevelToolbar ? metrics.topCutoutHeight : (isEditMode ? 32.0 : 26.0)
        let toolbarBottom = max(0.0, (metrics.usesNotchLevelToolbar ? metrics.topClearanceBelowCutout : 6.0) - scrollEdgeBleed)

        let horizontalPad = isScrollable
            ? (max(0.0, metrics.horizontalInnerPadding - scrollEdgeBleed) + scrollEdgeBleed)
            : metrics.horizontalInnerPadding
        let paddedRowW = metrics.gridViewportWidth + (
            isScrollable
                ? ((scrollEdgeBleed * 2.0) + (max(0.0, metrics.horizontalInnerPadding - scrollEdgeBleed) * 2.0))
                : (metrics.horizontalInnerPadding * 2.0)
        )
        let gridOriginX = ((metrics.bodyWidth - paddedRowW) / 2.0) + horizontalPad
        let gridOriginY = toolbarTop + toolbarH + toolbarBottom + scrollEdgeBleed

        let maxAnchorX = gridOriginX + max(0.0, metrics.gridViewportWidth - displaySize.width)
        let maxAnchorY = gridOriginY + max(0.0, metrics.gridViewportHeight - displaySize.height)
        let anchorX = min(max(gridOriginX + layoutFrame.minX, gridOriginX), maxAnchorX)
        let anchorY = min(max(gridOriginY + layoutFrame.minY, gridOriginY), maxAnchorY)
        return CGRect(x: anchorX, y: anchorY, width: displaySize.width, height: displaySize.height)
    }

    private func tileModuleContent(
        displayGridSize: ControlGridSize,
        displaySize: CGSize,
        isAnyGestureActiveOnTile: Bool,
        onExecute action: @escaping () -> Void
    ) -> some View {
        ControlModuleTileView(
            item: item,
            gridSize: displayGridSize,
            tileSize: displaySize,
            cellSize: metrics.cellSize,
            isEditMode: isEditMode,
            isSelected: isSelected,
            isHovered: isHovered,
            isPressed: false,
            isDraggingOrResizing: isAnyGestureActiveOnTile,
            viewModel: viewModel,
            onSliderDragStateChanged: onSliderDragStateChanged,
            onExecute: {
                guard !isEditMode else { return }
                guard Date().timeIntervalSince(enteredEditModeAt) > 0.35 else { return }
                action()
            },
            onCustomizeShortcuts: onEditShortcuts
        )
    }
}

// MARK: - Subtle Dark Matter Toolbar Icon Button

struct ToolbarIconButton: View {
    let systemImage: String
    var iconSize: CGFloat = 10
    var size: CGFloat = 22
    var idleFillOpacity: Double = 0.06
    var idleIconOpacity: Double = 0.48
    let help: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(.white.opacity(isHovered ? 0.95 : idleIconOpacity))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(ToolbarCirclePressStyle(isHovered: isHovered, idleFillOpacity: idleFillOpacity))
        .help(help)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

private struct ToolbarCirclePressStyle: ButtonStyle {
    let isHovered: Bool
    let idleFillOpacity: Double

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Circle()
                    .fill(Color.white.opacity(configuration.isPressed ? 0.25 : (isHovered ? 0.19 : idleFillOpacity)))
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.16), value: isHovered)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
