//
//  ControlCenterGridView.swift
//  DynamicNotch
//
//  iOS 26 / macOS 26 Tahoe customizable 4-column single-page Control Center grid
//  with magnetic drag-and-drop reordering, live curved corner resize handles,
//  edit-mode jiggle customization, and catalog sheet presentation.
//

import SwiftUI
import AppKit

struct ControlCenterGridView: View {

    let viewModel: NotchViewModel
    @ObservedObject var manager: ControlCenterManager = .shared
    let metrics: QuickActionMenuMetrics

    // Active drag / resize / slider tracking state
    @State private var activeGestureItemID: UUID? = nil
    @State private var enteredEditModeAt: Date = .distantPast

    @State private var dragState: ActiveDragState? = nil
    @State private var resizeState: ActiveResizeState? = nil
    @State private var previewItems: [ControlCenterItem]? = nil
    @State private var activeSliderPopup: ActiveSliderPopup? = nil
    @State private var isSliderPopupExpanded: Bool = false
    @State private var popupTransitionToken: Int = 0
    @State private var editingConnectivityItemID: UUID? = nil
    @State private var editingShortcutsItemID: UUID? = nil

    fileprivate struct ActiveDragState: Equatable {
        let itemID: UUID
        var translation: CGSize
        var snappedCol: Int
        var snappedRow: Int
    }

    fileprivate struct ActiveResizeState: Equatable {
        let itemID: UUID
        var translation: CGSize
        var snappedSize: ControlGridSize
    }

    fileprivate struct ActiveSliderPopup: Equatable {
        let itemID: UUID
        let kind: ControlModuleKind
        let anchorRect: CGRect
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if manager.isCatalogPresented {
                ControlCenterCatalogSheet(
                    manager: manager,
                    viewModel: viewModel,
                    metrics: metrics
                )
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    )
                )
                .zIndex(50)
            } else {
                let hasActivePopupOverlay = isSliderPopupExpanded || editingConnectivityItemID != nil || editingShortcutsItemID != nil
                mainGridContent
                    .blur(radius: hasActivePopupOverlay ? 4.0 : 0.0)
                    .scaleEffect(hasActivePopupOverlay ? 0.985 : 1.0)
                    .allowsHitTesting(activeSliderPopup == nil && editingConnectivityItemID == nil && editingShortcutsItemID == nil)
                    .animation(.spring(response: 0.32, dampingFraction: 0.80), value: isSliderPopupExpanded)
                    .animation(.spring(response: 0.32, dampingFraction: 0.80), value: editingConnectivityItemID != nil)
                    .animation(.spring(response: 0.32, dampingFraction: 0.80), value: editingShortcutsItemID != nil)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))

                if let popup = activeSliderPopup {
                    anchoredSliderPopupOverlay(for: popup)
                }

                if let editingID = editingConnectivityItemID,
                   let editingItem = manager.items.first(where: { $0.id == editingID && $0.kind == .connectivityCluster }) {
                    connectivityClusterEditorOverlay(for: editingItem)
                }

                if let editingID = editingShortcutsItemID,
                   let editingItem = manager.items.first(where: { $0.id == editingID && $0.kind == .shortcuts }) {
                    shortcutsEditorOverlay(for: editingItem)
                }
            }
        }
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .topLeading)
        .coordinateSpace(name: "ControlCenterOverlaySpace")
        .onChange(of: manager.isEditMode) { _, isEdit in
            if !isEdit {
                clearGestureStates()
            } else {
                dismissSliderPopup(animated: false)
            }
        }
        .onChange(of: manager.isCatalogPresented) { _, presented in
            if presented {
                dismissSliderPopup(animated: false)
                dismissConnectivityClusterEditor(animated: false)
                dismissShortcutsEditor(animated: false)
            }
        }
        .onExitCommand {
            if editingShortcutsItemID != nil {
                dismissShortcutsEditor(animated: true)
            } else if editingConnectivityItemID != nil {
                dismissConnectivityClusterEditor(animated: true)
            } else if activeSliderPopup != nil {
                dismissSliderPopup(animated: true)
            }
        }
        .onDisappear {
            clearGestureStates()
        }
    }

    // MARK: - Main Single-Page Grid Content

    private var scrollAxes: Axis.Set {
        var axes: Axis.Set = []
        if metrics.needsHorizontalScroll { axes.insert(.horizontal) }
        if metrics.needsVerticalScroll { axes.insert(.vertical) }
        return axes.isEmpty ? .vertical : axes
    }

    private var mainGridContent: some View {
        let isScrollable = metrics.needsVerticalScroll || metrics.needsHorizontalScroll
        let scrollEdgeBleed: CGFloat = isScrollable ? 3.0 : 0.0

        return VStack(spacing: 0) {
            topToolbar
                .padding(.top, metrics.usesNotchLevelToolbar ? 0.0 : (metrics.topCutoutHeight + metrics.topClearanceBelowCutout))
                .padding(.horizontal, metrics.horizontalInnerPadding)
                .padding(.bottom, max(0, (metrics.usesNotchLevelToolbar ? metrics.topClearanceBelowCutout : 6.0) - scrollEdgeBleed))

            if isScrollable {
                // Horizontal & Vertical Single-Page Scrollable Canvas with anti-clipping bleed
                ScrollView(scrollAxes, showsIndicators: false) {
                    gridCanvas
                        .frame(width: metrics.gridWidth, height: metrics.gridContentHeight, alignment: .topLeading)
                        .padding(scrollEdgeBleed)
                }
                .scrollDisabled(activeGestureItemID != nil || manager.isDraggingOrResizing || activeSliderPopup != nil)
                .frame(
                    width: metrics.gridViewportWidth + (scrollEdgeBleed * 2.0),
                    height: metrics.gridViewportHeight + (scrollEdgeBleed * 2.0)
                )
                .padding(.horizontal, max(0, metrics.horizontalInnerPadding - scrollEdgeBleed))
                .padding(.bottom, max(0, metrics.bottomInnerPadding - scrollEdgeBleed))
            } else {
                // Non-scrollable fit: render directly without NSClipView so row-0/col-0 rims and shadows are never sliced
                gridCanvas
                    .frame(width: metrics.gridWidth, height: metrics.gridContentHeight, alignment: .topLeading)
                    .frame(width: metrics.gridViewportWidth, height: metrics.gridViewportHeight, alignment: .topLeading)
                    .padding(.horizontal, metrics.horizontalInnerPadding)
                    .padding(.bottom, metrics.bottomInnerPadding)
            }
        }
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .top)
    }

    // MARK: - Top Toolbar (Normal vs Edit Mode)

    private var topToolbar: some View {
        HStack(spacing: 6) {
            if manager.isEditMode {
                // + Denetim Ekle Pill
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                        manager.isCatalogPresented = true
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text("Denetim Ekle")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.14))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                            )
                    )
                }
                .buttonStyle(.plain)
                .help("Yeni denetim ve boyut ekle")

                // Reset Layout Button
                ToolbarIconButton(
                    systemImage: "arrow.counterclockwise",
                    iconSize: 10,
                    size: 26,
                    idleFillOpacity: 0.11,
                    idleStrokeOpacity: 0.14,
                    idleIconOpacity: 0.86,
                    help: "Varsayılan yatay çentik düzenine sıfırla"
                ) {
                    manager.resetToDefaults()
                }

                // Icon Background Style Toggle ("Siyah İkon" / "Renkli İkon")
                Button {
                    manager.toggleBlackIconBackgrounds()
                } label: {
                    HStack(spacing: 4.5) {
                        Circle()
                            .fill(manager.useBlackIconBackgrounds ? Color.black : Color.notchBlue)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                            )
                            .frame(width: 10, height: 10)
                        Text(manager.useBlackIconBackgrounds ? "Siyah İkon" : "Renkli İkon")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(.white.opacity(0.92))
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.12))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                            )
                    )
                }
                .buttonStyle(.plain)
                .help(manager.useBlackIconBackgrounds ? "İkon arkaplanlarını canlı Apple renklerine döndür" : "İkon arkaplanlarını düz siyah yap")

                Spacer()

                // Bitti Done Pill
                Button {
                    manager.exitEditMode()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("Bitti")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.black.opacity(0.90))
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.94))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.55), lineWidth: 0.5)
                            )
                    )
                }
                .buttonStyle(.plain)
                .help("Düzenleme modundan çık")
            } else {
                // Quick Add (+)
                ToolbarIconButton(
                    systemImage: "plus",
                    iconSize: 10,
                    size: 22,
                    idleFillOpacity: 0.06,
                    idleStrokeOpacity: 0.07,
                    idleIconOpacity: 0.48,
                    help: "Denetim Ekle"
                ) {
                    enteredEditModeAt = Date()
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                        manager.isEditMode = true
                        manager.isCatalogPresented = true
                    }
                }

                Spacer()

                // Quick Edit Toggle
                ToolbarIconButton(
                    systemImage: "slider.horizontal.3",
                    iconSize: 10,
                    size: 22,
                    idleFillOpacity: 0.06,
                    idleStrokeOpacity: 0.07,
                    idleIconOpacity: 0.48,
                    help: "Düzeni Özelleştir (Basılı Tutarak da Düzenlenebilir)"
                ) {
                    enterEditMode(selecting: nil)
                }
            }
        }
        .frame(height: metrics.usesNotchLevelToolbar ? metrics.topCutoutHeight : (manager.isEditMode ? 32 : 26))
        .animation(.spring(response: 0.30, dampingFraction: 0.78), value: manager.isEditMode)
    }

    // MARK: - 4-Column Free Placement Grid Canvas

    private var gridCanvas: some View {
        ZStack(alignment: .topLeading) {
            // 1. Background slot guides in Edit Mode (also intercepts empty-space clicks)
            if manager.isEditMode {
                ControlCenterEmptySlotGuidesCanvas(
                    rows: max(1, manager.occupiedRowCount),
                    cols: max(ControlGridLayoutEngine.minimumColumnCount, manager.occupiedColumnCount),
                    cellSize: metrics.cellSize,
                    gridSpacing: metrics.gridSpacing
                )
                .equatable()
                .frame(width: metrics.gridWidth, height: metrics.gridContentHeight)
                .contentShape(Rectangle())
                .onTapGesture {
                    manager.selectedItemID = nil
                }
                .transition(.opacity)
            }

            // 2. Magnetic Snap Ghost Preview during active Drag or Corner Resize
            if let drag = dragState,
               let item = previewItems?.first(where: { $0.id == drag.itemID }) ?? manager.items.first(where: { $0.id == drag.itemID }) {
                let targetCol = previewItems != nil ? item.col : drag.snappedCol
                let targetRow = previewItems != nil ? item.row : drag.snappedRow
                let ghostFrame = ControlGridLayoutEngine.itemFrame(
                    col: targetCol,
                    row: targetRow,
                    colSpan: item.colSpan,
                    rowSpan: item.rowSpan,
                    cellSize: metrics.cellSize,
                    spacing: metrics.gridSpacing
                )
                ghostSnapOverlay(
                    gridSize: item.gridSize,
                    accentColor: item.kind.accentColor,
                    frame: ghostFrame
                )
            } else if let resize = resizeState,
                      let item = previewItems?.first(where: { $0.id == resize.itemID }) ?? manager.items.first(where: { $0.id == resize.itemID }) {
                let coord = previewItems != nil
                    ? (col: item.col, row: item.row)
                    : ControlGridLayoutEngine.resolvedResizeCoordinate(
                        for: item,
                        to: resize.snappedSize,
                        maxColumns: manager.occupiedColumnCount
                    )
                let ghostFrame = ControlGridLayoutEngine.itemFrame(
                    col: coord.col,
                    row: coord.row,
                    colSpan: resize.snappedSize.colSpan,
                    rowSpan: resize.snappedSize.rowSpan,
                    cellSize: metrics.cellSize,
                    spacing: metrics.gridSpacing
                )
                ghostSnapOverlay(
                    gridSize: resize.snappedSize,
                    accentColor: item.kind.accentColor,
                    frame: ghostFrame
                )
            }

            // 3. Interactive Placed Control Center Modules
            ForEach(Array(manager.items.enumerated()), id: \.element.id) { index, item in
                tileWrapper(for: item, index: index)
            }
        }
        .coordinateSpace(name: "ControlCenterGridSpace")
    }

    private func ghostSnapOverlay(gridSize: ControlGridSize, accentColor: Color, frame: CGRect) -> some View {
        let shape = LiquidGlassTileShape(gridSize: gridSize, cellSize: metrics.cellSize)
        return shape
            .fill(accentColor.opacity(0.16))
            .overlay(
                shape
                    .strokeBorder(
                        Color.white.opacity(0.55),
                        style: StrokeStyle(lineWidth: 1.4, dash: [5, 4])
                    )
            )
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: frame)
            .zIndex(2)
            .allowsHitTesting(false)
    }

    // MARK: - Individual Tile Wrapper (Isolated Hover per Tile)

    @ViewBuilder
    private func tileWrapper(for item: ControlCenterItem, index: Int) -> some View {
        let isDraggingThis = (dragState?.itemID == item.id)
        let isResizingThis = (resizeState?.itemID == item.id)
        let previewItem = previewItems?.first(where: { $0.id == item.id })

        ControlCenterGridTileCell(
            item: item,
            previewItem: previewItem,
            index: index,
            metrics: metrics,
            viewModel: viewModel,
            manager: manager,
            isEditMode: manager.isEditMode,
            isSelected: manager.selectedItemID == item.id,
            isManagerDraggingOrResizing: manager.isDraggingOrResizing,
            isOtherGestureActive: (activeGestureItemID != nil) || manager.isDraggingOrResizing,
            occupiedColumnCount: manager.occupiedColumnCount,
            occupiedRowCount: manager.occupiedRowCount,
            enteredEditModeAt: enteredEditModeAt,
            activeDrag: isDraggingThis ? dragState : nil,
            activeResize: isResizingThis ? resizeState : nil,
            canStartDrag: resizeState == nil && (dragState == nil || dragState?.itemID == item.id),
            canStartResize: dragState == nil && (resizeState == nil || resizeState?.itemID == item.id),
            onSliderDragStateChanged: { isDraggingSlider in
                activeGestureItemID = isDraggingSlider ? item.id : nil
            },
            onOpenCompactSliderPopup: { tappedItem, anchorRect in
                openCompactSliderPopup(for: tappedItem, anchorRect: anchorRect)
            },
            onEditConnectivityCluster: item.kind == .connectivityCluster ? {
                openConnectivityClusterEditor(for: item)
            } : nil,
            onEditShortcuts: item.kind == .shortcuts ? {
                openShortcutsEditor(for: item)
            } : nil,
            onEnterEditMode: {
                enterEditMode(selecting: item.id)
            },
            onDragChanged: { snappedCol, snappedRow, translation in
                if dragState == nil {
                    activeGestureItemID = item.id
                    manager.isDraggingOrResizing = true
                    manager.selectedItemID = item.id
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                }
                let snapChanged = dragState == nil ||
                    dragState?.snappedCol != snappedCol ||
                    dragState?.snappedRow != snappedRow
                if snapChanged {
                    if dragState != nil {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    }
                    let nextPreview = ControlGridLayoutEngine.moveItem(
                        id: item.id,
                        toCol: snappedCol,
                        toRow: snappedRow,
                        maxColumns: manager.occupiedColumnCount,
                        in: manager.items
                    )
                    updatePreviewLayout(nextPreview)
                }
                dragState = ActiveDragState(
                    itemID: item.id,
                    translation: translation,
                    snappedCol: snappedCol,
                    snappedRow: snappedRow
                )
            },
            onDragEnded: {
                guard let finishedDrag = dragState, finishedDrag.itemID == item.id else { return }
                let targetCols = manager.occupiedColumnCount
                dragState = nil
                previewItems = nil
                activeGestureItemID = nil
                manager.isDraggingOrResizing = false
                manager.previewMinimumRowCount = 0
                manager.moveItem(
                    id: item.id,
                    toCol: finishedDrag.snappedCol,
                    toRow: finishedDrag.snappedRow,
                    maxColumns: targetCols
                )
            },
            onResizeChanged: { proposedW, proposedH, translation in
                if resizeState == nil {
                    activeGestureItemID = item.id
                    manager.isDraggingOrResizing = true
                    manager.selectedItemID = item.id
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                }
                let nearest = closestSupportedSize(
                    for: item.kind,
                    proposedWidth: proposedW,
                    proposedHeight: proposedH
                )
                let snapChanged = resizeState == nil || resizeState?.snappedSize != nearest
                if snapChanged {
                    if resizeState != nil {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
                    }
                    let nextPreview = ControlGridLayoutEngine.resizeItem(
                        id: item.id,
                        to: nearest,
                        maxColumns: manager.occupiedColumnCount,
                        in: manager.items
                    )
                    updatePreviewLayout(nextPreview)
                }
                resizeState = ActiveResizeState(
                    itemID: item.id,
                    translation: translation,
                    snappedSize: nearest
                )
            },
            onResizeEnded: {
                guard let finishedResize = resizeState, finishedResize.itemID == item.id else { return }
                let targetCols = manager.occupiedColumnCount
                resizeState = nil
                previewItems = nil
                activeGestureItemID = nil
                manager.isDraggingOrResizing = false
                manager.previewMinimumRowCount = 0
                manager.resizeItem(
                    id: item.id,
                    to: finishedResize.snappedSize,
                    maxColumns: targetCols
                )
            },
            contextMenuBuilder: {
                AnyView(tileContextMenu(for: item))
            }
        )
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func tileContextMenu(for item: ControlCenterItem) -> some View {
        if item.kind.supportedSizes.count > 1 {
            Menu {
                ForEach(item.kind.supportedSizes) { size in
                    Button {
                        manager.resizeItem(id: item.id, to: size)
                    } label: {
                        if item.gridSize == size {
                            Label(size.displayLabel, systemImage: "checkmark")
                        } else {
                            Text(size.displayLabel)
                        }
                    }
                }
            } label: {
                Label("Boyut Değiştir", systemImage: "arrow.up.left.and.arrow.down.right")
            }

            if item.kind == .connectivityCluster {
                Button {
                    openConnectivityClusterEditor(for: item)
                } label: {
                    Label("Küme Öğelerini Düzenle...", systemImage: "square.grid.2x2")
                }
            } else if item.kind == .shortcuts {
                Button {
                    openShortcutsEditor(for: item)
                } label: {
                    Label("Kestirmeleri Seç...", systemImage: "slider.horizontal.3")
                }

                Button {
                    ShortcutsWidgetManager.shared.loadShortcutsIfNeeded(force: true)
                } label: {
                    Label("Listeyi Yenile", systemImage: "arrow.clockwise")
                }

                Button {
                    ShortcutsWidgetManager.shared.openShortcutsApp()
                } label: {
                    Label("Kestirmeler'i Aç", systemImage: "arrow.up.forward.app")
                }
            }

            Divider()
        } else if item.kind == .connectivityCluster {
            Button {
                openConnectivityClusterEditor(for: item)
            } label: {
                Label("Küme Öğelerini Düzenle...", systemImage: "square.grid.2x2")
            }

            Divider()
        } else if item.kind == .shortcuts {
            Button {
                openShortcutsEditor(for: item)
            } label: {
                Label("Kestirmeleri Seç...", systemImage: "slider.horizontal.3")
            }

            Button {
                ShortcutsWidgetManager.shared.loadShortcutsIfNeeded(force: true)
            } label: {
                Label("Listeyi Yenile", systemImage: "arrow.clockwise")
            }

            Button {
                ShortcutsWidgetManager.shared.openShortcutsApp()
            } label: {
                Label("Kestirmeler'i Aç", systemImage: "arrow.up.forward.app")
            }

            Divider()
        }

        if manager.isEditMode {
            Button {
                manager.exitEditMode()
            } label: {
                Label("Düzenlemeyi Bitir", systemImage: "checkmark.circle")
            }
        } else {
            Button {
                enterEditMode(selecting: item.id)
            } label: {
                Label("Düzeni Özelleştir", systemImage: "pencil")
            }
        }

        Button {
            enteredEditModeAt = Date()
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                manager.isEditMode = true
                manager.isCatalogPresented = true
            }
        } label: {
            Label("Denetim Ekle...", systemImage: "plus.circle")
        }

        Button {
            manager.toggleBlackIconBackgrounds()
        } label: {
            Label(
                manager.useBlackIconBackgrounds ? "Renkli İkon Arkaplanları" : "Düz Siyah İkon Arkaplanları",
                systemImage: manager.useBlackIconBackgrounds ? "paintpalette.fill" : "circle.fill"
            )
        }

        Divider()

        Button(role: .destructive) {
            manager.removeItem(id: item.id)
        } label: {
            Label("Kaldır", systemImage: "trash")
        }

        Button {
            manager.resetToDefaults()
        } label: {
            Label("Varsayılanlara Sıfırla", systemImage: "arrow.counterclockwise")
        }
    }

    // MARK: - Helpers

    private func closestSupportedSize(
        for kind: ControlModuleKind,
        proposedWidth: CGFloat,
        proposedHeight: CGFloat
    ) -> ControlGridSize {
        let supported = kind.supportedSizes
        guard !supported.isEmpty else { return kind.defaultSize }

        var best = supported[0]
        var bestDistance = CGFloat.greatestFiniteMagnitude

        for candidate in supported {
            let px = candidate.pixelSize(cellSize: metrics.cellSize, spacing: metrics.gridSpacing)
            let dx = px.width - proposedWidth
            let dy = px.height - proposedHeight
            let dist = hypot(dx, dy)
            if dist < bestDistance {
                bestDistance = dist
                best = candidate
            }
        }
        return best
    }

    private func enterEditMode(selecting id: UUID?) {
        enteredEditModeAt = Date()
        activeGestureItemID = nil
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
            manager.isEditMode = true
            manager.selectedItemID = id
        }
    }

    private func updatePreviewLayout(_ nextPreview: [ControlCenterItem]) {
        previewItems = nextPreview
        let neededRows = ControlGridLayoutEngine.occupiedRowCount(in: nextPreview)
        let targetPreviewRows = neededRows > manager.baseEditRowCount ? neededRows : 0
        if manager.previewMinimumRowCount != targetPreviewRows {
            manager.previewMinimumRowCount = targetPreviewRows
            viewModel.refreshSquareMenuBounds(animated: true)
        }
    }

    @ViewBuilder
    private func anchoredSliderPopupOverlay(for popup: ActiveSliderPopup) -> some View {
        let targetW = min(252.0, max(210.0, metrics.bodyWidth - 28.0))
        let targetH: CGFloat = 88.0
        let minX: CGFloat = 14.0
        let maxX = max(minX, metrics.bodyWidth - targetW - 14.0)
        let minY = metrics.topCutoutHeight + metrics.topClearanceBelowCutout + 4.0
        let maxY = max(minY, metrics.totalPanelHeight - targetH - 12.0)
        let targetX = min(max(popup.anchorRect.midX - (targetW / 2.0), minX), maxX)
        let targetY = min(max(popup.anchorRect.midY - (targetH / 2.0), minY), maxY)

        let originW = max(44.0, popup.anchorRect.width)
        let originH = max(44.0, popup.anchorRect.height)
        let originX = popup.anchorRect.minX
        let originY = popup.anchorRect.minY

        let currentW = isSliderPopupExpanded ? targetW : originW
        let currentH = isSliderPopupExpanded ? targetH : originH
        let currentX = isSliderPopupExpanded ? targetX : originX
        let currentY = isSliderPopupExpanded ? targetY : originY
        let currentCornerRadius = isSliderPopupExpanded ? 22.0 : (min(originW, originH) / 2.0)

        Color.black.opacity(isSliderPopupExpanded ? 0.38 : 0.0)
            .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight)
            .contentShape(Rectangle())
            .onTapGesture {
                dismissSliderPopup()
            }
            .zIndex(19)

        ControlCenterCompactSliderPopup(
            kind: popup.kind,
            viewModel: viewModel,
            isExpanded: isSliderPopupExpanded,
            expandedSize: CGSize(width: targetW, height: targetH),
            currentSize: CGSize(width: currentW, height: currentH),
            cornerRadius: currentCornerRadius,
            onDismiss: {
                dismissSliderPopup()
            }
        )
        .offset(x: currentX, y: currentY)
        .zIndex(20)
    }

    private func openCompactSliderPopup(for item: ControlCenterItem, anchorRect: CGRect) {
        dismissConnectivityClusterEditor(animated: false)
        dismissShortcutsEditor(animated: false)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        popupTransitionToken &+= 1
        let token = popupTransitionToken

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isSliderPopupExpanded = false
            activeSliderPopup = ActiveSliderPopup(
                itemID: item.id,
                kind: item.kind,
                anchorRect: anchorRect
            )
        }

        DispatchQueue.main.async {
            guard token == popupTransitionToken else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                isSliderPopupExpanded = true
            }
        }
    }

    @ViewBuilder
    private func connectivityClusterEditorOverlay(for item: ControlCenterItem) -> some View {
        let targetW = min(334.0, max(268.0, metrics.bodyWidth - 28.0))
        let availableH = max(180.0, metrics.totalPanelHeight - metrics.topCutoutHeight - metrics.topClearanceBelowCutout - 16.0)
        let targetH = min(228.0, availableH)
        let originX = (metrics.bodyWidth - targetW) / 2.0
        let originY = metrics.topCutoutHeight + metrics.topClearanceBelowCutout + max(2.0, (availableH - targetH) / 2.0)

        Color.black.opacity(0.42)
            .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight)
            .contentShape(Rectangle())
            .onTapGesture {
                dismissConnectivityClusterEditor()
            }
            .zIndex(24)

        ControlCenterConnectivityEditorPopup(
            item: item,
            manager: manager,
            viewModel: viewModel,
            popupSize: CGSize(width: targetW, height: targetH),
            onDismiss: {
                dismissConnectivityClusterEditor()
            }
        )
        .offset(x: originX, y: originY)
        .transition(.scale(scale: 0.90).combined(with: .opacity))
        .zIndex(25)
    }

    private func openConnectivityClusterEditor(for item: ControlCenterItem) {
        dismissSliderPopup(animated: false)
        dismissShortcutsEditor(animated: false)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        viewModel.beginControlInteraction()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
            editingConnectivityItemID = item.id
        }
    }

    private func dismissConnectivityClusterEditor(animated: Bool = true) {
        guard editingConnectivityItemID != nil else { return }
        viewModel.setHoveringInteractiveScrollZone(false)
        viewModel.endControlInteraction(delay: 0.25)
        if animated {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                editingConnectivityItemID = nil
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                editingConnectivityItemID = nil
            }
        }
    }

    @ViewBuilder
    private func shortcutsEditorOverlay(for item: ControlCenterItem) -> some View {
        let targetW = min(334.0, max(268.0, metrics.bodyWidth - 28.0))
        let availableH = max(180.0, metrics.totalPanelHeight - metrics.topCutoutHeight - metrics.topClearanceBelowCutout - 16.0)
        let targetH = min(236.0, availableH)
        let originX = (metrics.bodyWidth - targetW) / 2.0
        let originY = metrics.topCutoutHeight + metrics.topClearanceBelowCutout + max(2.0, (availableH - targetH) / 2.0)

        Color.black.opacity(0.42)
            .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight)
            .contentShape(Rectangle())
            .onTapGesture {
                dismissShortcutsEditor()
            }
            .zIndex(24)

        ControlCenterShortcutsEditorPopup(
            item: item,
            manager: manager,
            viewModel: viewModel,
            popupSize: CGSize(width: targetW, height: targetH),
            onDismiss: {
                dismissShortcutsEditor()
            }
        )
        .offset(x: originX, y: originY)
        .transition(.scale(scale: 0.90).combined(with: .opacity))
        .zIndex(25)
    }

    private func openShortcutsEditor(for item: ControlCenterItem) {
        dismissSliderPopup(animated: false)
        dismissConnectivityClusterEditor(animated: false)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        viewModel.beginControlInteraction()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
            editingShortcutsItemID = item.id
        }
    }

    private func dismissShortcutsEditor(animated: Bool = true) {
        guard editingShortcutsItemID != nil else { return }
        viewModel.setHoveringInteractiveScrollZone(false)
        viewModel.endControlInteraction(delay: 0.25)
        if animated {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                editingShortcutsItemID = nil
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                editingShortcutsItemID = nil
            }
        }
    }

    private func dismissSliderPopup(animated: Bool = true) {
        guard activeSliderPopup != nil else { return }
        popupTransitionToken &+= 1
        let token = popupTransitionToken

        if !animated {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isSliderPopupExpanded = false
                activeSliderPopup = nil
            }
            return
        }

        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            isSliderPopupExpanded = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            guard token == popupTransitionToken, !isSliderPopupExpanded else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                activeSliderPopup = nil
            }
        }
    }

    private func clearGestureStates() {
        popupTransitionToken &+= 1
        dragState = nil
        resizeState = nil
        previewItems = nil
        isSliderPopupExpanded = false
        activeSliderPopup = nil
        if editingConnectivityItemID != nil {
            editingConnectivityItemID = nil
            viewModel.endControlInteraction(delay: 0.20)
        }
        if editingShortcutsItemID != nil {
            editingShortcutsItemID = nil
            viewModel.endControlInteraction(delay: 0.20)
        }
        viewModel.setHoveringInteractiveScrollZone(false)
        activeGestureItemID = nil
        manager.isDraggingOrResizing = false
        if manager.previewMinimumRowCount != 0 {
            manager.previewMinimumRowCount = 0
            viewModel.refreshSquareMenuBounds(animated: true)
        }
    }
}

// MARK: - Edit Mode Slot Guides (Single Canvas Draw Pass)

private struct ControlCenterEmptySlotGuidesCanvas: View, Equatable {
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

private struct ControlCenterGridTileCell: View {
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
    let contextMenuBuilder: () -> AnyView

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
            Group {
                if item.kind.isContinuousSlider && displayGridSize == .w1h1 {
                    GeometryReader { tileGeo in
                        tileModuleContent(
                            displayGridSize: displayGridSize,
                            displaySize: displaySize,
                            isAnyGestureActiveOnTile: isAnyGestureActiveOnTile,
                            onExecute: {
                                let liveRect = tileGeo.frame(in: .named("ControlCenterOverlaySpace"))
                                onOpenCompactSliderPopup(item, liveRect)
                            }
                        )
                    }
                    .frame(width: displaySize.width, height: displaySize.height)
                } else {
                    tileModuleContent(
                        displayGridSize: displayGridSize,
                        displaySize: displaySize,
                        isAnyGestureActiveOnTile: isAnyGestureActiveOnTile,
                        onExecute: {
                            manager.execute(kind: item.kind, viewModel: viewModel)
                        }
                    )
                }
            }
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

private struct ToolbarIconButton: View {
    let systemImage: String
    var iconSize: CGFloat = 10
    var size: CGFloat = 22
    var idleFillOpacity: Double = 0.06
    var idleStrokeOpacity: Double = 0.07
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
                .background(
                    Circle()
                        .fill(Color.white.opacity(isHovered ? 0.14 : idleFillOpacity))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isHovered ? 0.18 : idleStrokeOpacity), lineWidth: 0.5)
                        )
                )
        }
        .buttonStyle(.plain)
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

// MARK: - In-Place Anchored Liquid Glass Popup for 1x1 Continuous Sliders

private struct ControlCenterCompactSliderPopup: View {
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

private struct CompactVolumePopupView: View {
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

private struct CompactBrightnessPopupView: View {
    @ObservedObject var brightnessObserver: BrightnessObserver
    let viewModel: NotchViewModel
    let isExpanded: Bool
    let expandedSize: CGSize
    let currentSize: CGSize
    let cornerRadius: CGFloat
    let onDismiss: () -> Void

    private var displaySubtitle: String {
        let raw = (NSScreen.main?.localizedName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty || raw.lowercased().contains("built-in") {
            return "Dahili Ekran"
        }
        return raw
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

private struct CompactKeyboardPopupView: View {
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

private struct LiquidGlassSliderPopupCard: View {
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
            ZStack {
                shape
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)

                shape
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.45))

                shape
                    .fill(
                        RadialGradient(
                            colors: [activeTint.opacity(0.18), .clear],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: 190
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
            .frame(width: currentSize.width, height: currentSize.height)
            .clipShape(shape)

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

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(isHoveringClose ? 0.96 : 0.72))
                            .frame(width: 20, height: 20)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(isHoveringClose ? 0.18 : 0.10))
                            )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.12)) {
                            isHoveringClose = hovering
                        }
                        LiquidGlassSliderCursor.setPointingHand(hovering)
                    }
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

// MARK: - Edit Mode Connectivity Cluster Badge & Liquid Glass In-Place Editor Popup

private struct ControlCenterEditClusterBadge: View {
    var helpText: String = "Küme öğelerini düzenle"
    let onTap: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            onTap()
        } label: {
            ZStack {
                Circle()
                    .fill(Color(white: isHovered ? 0.26 : 0.15).opacity(0.94))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(isHovered ? 0.56 : 0.34), lineWidth: 0.75)
                    )
                    .frame(width: 19, height: 19)
                    .shadow(color: Color.black.opacity(0.45), radius: 3, y: 1.5)

                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.95))
            }
            .frame(width: 24, height: 24)
            .contentShape(Circle())
            .scaleEffect(isHovered ? 1.12 : 1.0)
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovering in
            withAnimation(.spring(response: 0.18, dampingFraction: 0.78)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            if isHovered {
                isHovered = false
                LiquidGlassSliderCursor.setPointingHand(false)
            }
        }
    }
}

private struct ControlCenterConnectivityEditorPopup: View {
    let item: ControlCenterItem
    @ObservedObject var manager: ControlCenterManager
    let viewModel: NotchViewModel
    let popupSize: CGSize
    let onDismiss: () -> Void

    @State private var isHoveringClose: Bool = false

    private var gridSize: ControlGridSize {
        item.gridSize
    }

    private var maxCount: Int {
        gridSize.connectivityClusterMaxItems
    }

    private var currentControls: [ConnectivityControlKind] {
        item.resolvedConnectivityItems(for: gridSize)
    }

    private var defaultControls: [ConnectivityControlKind] {
        ConnectivityControlKind.defaultItems(for: gridSize)
    }

    private var isCustomized: Bool {
        currentControls != defaultControls
    }

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        ZStack {
            ZStack {
                shape
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)

                shape
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.48))

                shape
                    .fill(
                        RadialGradient(
                            colors: [ControlModuleKind.connectivityCluster.accentColor.opacity(0.18), .clear],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: 240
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
            .frame(width: popupSize.width, height: popupSize.height)
            .clipShape(shape)

            VStack(alignment: .leading, spacing: 10) {
                headerRow

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(ConnectivityControlKind.allCases) { control in
                            let isSelected = currentControls.contains(control)
                            let canRemove = isSelected && currentControls.count > 1
                            let canAdd = !isSelected && currentControls.count < maxCount

                            ConnectivityEditorGridTile(
                                control: control,
                                isSelected: isSelected,
                                isDisabled: isSelected ? !canRemove : !canAdd,
                                useBlackIconBackgrounds: manager.useBlackIconBackgrounds
                            ) {
                                toggleControl(control)
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
                .onHover { hovering in
                    viewModel.setHoveringInteractiveScrollZone(hovering)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: popupSize.width, height: popupSize.height)
        }
        .frame(width: popupSize.width, height: popupSize.height)
        .clipShape(shape)
        .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 8)
        .onDisappear {
            isHoveringClose = false
            viewModel.setHoveringInteractiveScrollZone(false)
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(ControlModuleKind.connectivityCluster.accentColor.opacity(0.20))
                    .frame(width: 24, height: 24)
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ControlModuleKind.connectivityCluster.accentColor)
            }

            VStack(alignment: .leading, spacing: 0.5) {
                Text("Bağlantı Kümesi")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(gridSize.displayLabel) için en fazla \(maxCount) öğe")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.52))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text("\(currentControls.count)/\(maxCount)")
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.86))
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.11))
                )
                .contentTransition(.numericText())

            if isCustomized {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    manager.updateConnectivityItems(id: item.id, items: defaultControls)
                } label: {
                    Text("Sıfırla")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.86))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.12))
                        )
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }
            }

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white.opacity(isHoveringClose ? 0.96 : 0.72))
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(isHoveringClose ? 0.18 : 0.10))
                    )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    isHoveringClose = hovering
                }
                LiquidGlassSliderCursor.setPointingHand(hovering)
            }
        }
    }

    private func toggleControl(_ control: ConnectivityControlKind) {
        var next = currentControls
        if let idx = next.firstIndex(of: control) {
            guard next.count > 1 else { return }
            next.remove(at: idx)
        } else {
            guard next.count < maxCount else { return }
            next.append(control)
        }
        manager.updateConnectivityItems(id: item.id, items: next)
    }
}

private struct ConnectivityEditorGridTile: View {
    let control: ConnectivityControlKind
    let isSelected: Bool
    let isDisabled: Bool
    let useBlackIconBackgrounds: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? (useBlackIconBackgrounds ? Color.black : control.accentColor)
                                : Color.white.opacity(0.10)
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isSelected ? 0.26 : 0.10), lineWidth: 0.5)
                        )
                        .frame(width: 20, height: 20)

                    Image(systemName: control.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(control.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.74))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(isHovered ? 0.20 : 0.15)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.10 : 0.05)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(isSelected ? 0.30 : (isHovered && !isDisabled ? 0.16 : 0.08)),
                                lineWidth: 0.5
                            )
                    )
            )
            .opacity(isDisabled && !isSelected ? 0.36 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering && !isDisabled)
        }
        .onDisappear {
            isHovered = false
        }
    }
}

// MARK: - Edit Mode / Quick Shortcuts Picker Liquid Glass Popup

private struct ControlCenterShortcutsEditorPopup: View {
    let item: ControlCenterItem
    @ObservedObject var manager: ControlCenterManager
    @ObservedObject private var shortcutsManager = ShortcutsWidgetManager.shared
    let viewModel: NotchViewModel
    let popupSize: CGSize
    let onDismiss: () -> Void

    @State private var isHoveringRefresh: Bool = false
    @State private var isHoveringClose: Bool = false

    private var gridSize: ControlGridSize {
        item.gridSize
    }

    private var maxCount: Int {
        gridSize.shortcutMaxItems
    }

    private var selectedShortcuts: [String] {
        item.pinnedShortcuts ?? []
    }

    private var orderedShortcutNames: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for name in selectedShortcuts where seen.insert(name).inserted {
            result.append(name)
        }
        for name in shortcutsManager.shortcutNames where seen.insert(name).inserted {
            result.append(name)
        }
        return result
    }

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        ZStack {
            ZStack {
                shape
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)

                shape
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.48))

                shape
                    .fill(
                        RadialGradient(
                            colors: [ControlModuleKind.shortcuts.accentColor.opacity(0.18), .clear],
                            center: .topLeading,
                            startRadius: 4,
                            endRadius: 240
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
            .frame(width: popupSize.width, height: popupSize.height)
            .clipShape(shape)

            VStack(alignment: .leading, spacing: 10) {
                headerRow
                contentBody
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: popupSize.width, height: popupSize.height)
        }
        .frame(width: popupSize.width, height: popupSize.height)
        .clipShape(shape)
        .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 8)
        .onAppear {
            shortcutsManager.loadShortcutsIfNeeded()
        }
        .onDisappear {
            isHoveringRefresh = false
            isHoveringClose = false
            viewModel.setHoveringInteractiveScrollZone(false)
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(ControlModuleKind.shortcuts.accentColor.opacity(0.20))
                    .frame(width: 24, height: 24)
                Image(systemName: ControlModuleKind.shortcuts.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ControlModuleKind.shortcuts.accentColor)
            }

            VStack(alignment: .leading, spacing: 0.5) {
                Text("Kestirmeler")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(
                    item.hasCustomPinnedShortcuts
                        ? "\(gridSize.displayLabel) için en fazla \(maxCount) kestirme"
                        : "Otomatik mod · en fazla \(maxCount) seçim"
                )
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(.white.opacity(0.52))
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text("\(selectedShortcuts.count)/\(maxCount)")
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.86))
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.11))
                )
                .contentTransition(.numericText())

            if item.hasCustomPinnedShortcuts {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    manager.updatePinnedShortcuts(id: item.id, shortcuts: nil)
                } label: {
                    Text("Otomatik")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.86))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.12))
                        )
                }
                .buttonStyle(.plain)
                .help("Otomatik kestirme listesine döndür")
                .onHover { hovering in
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }
            }

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                shortcutsManager.loadShortcutsIfNeeded(force: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white.opacity(isHoveringRefresh ? 0.96 : 0.72))
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(isHoveringRefresh ? 0.18 : 0.10))
                    )
            }
            .buttonStyle(.plain)
            .help("Kestirmeler listesini yenile")
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    isHoveringRefresh = hovering
                }
                LiquidGlassSliderCursor.setPointingHand(hovering)
            }

            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white.opacity(isHoveringClose ? 0.96 : 0.72))
                    .frame(width: 20, height: 20)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(isHoveringClose ? 0.18 : 0.10))
                    )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    isHoveringClose = hovering
                }
                LiquidGlassSliderCursor.setPointingHand(hovering)
            }
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        let names = orderedShortcutNames
        if shortcutsManager.isLoading && names.isEmpty {
            VStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Kestirmeler yükleniyor...")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if names.isEmpty {
            VStack(spacing: 10) {
                Text("Kestirme bulunamadı")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.84))
                HStack(spacing: 8) {
                    Button {
                        shortcutsManager.loadShortcutsIfNeeded(force: true)
                    } label: {
                        Label("Yenile", systemImage: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.90))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        shortcutsManager.openShortcutsApp()
                    } label: {
                        Label("Kestirmeler'i Aç", systemImage: "arrow.up.forward.app")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.black.opacity(0.88))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.92)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(names, id: \.self) { name in
                        let selIdx = selectedShortcuts.firstIndex(of: name)
                        let isSelected = (selIdx != nil)
                        let canAdd = !isSelected && selectedShortcuts.count < maxCount

                        ShortcutsEditorGridTile(
                            name: name,
                            selectionOrder: selIdx.map { $0 + 1 },
                            isSelected: isSelected,
                            isDisabled: !isSelected && !canAdd,
                            accentColor: ControlModuleKind.shortcuts.accentColor
                        ) {
                            toggleShortcut(name)
                        }
                    }
                }
                .padding(.vertical, 1)
            }
            .onHover { hovering in
                viewModel.setHoveringInteractiveScrollZone(hovering)
            }
        }
    }

    private func toggleShortcut(_ name: String) {
        var next = selectedShortcuts
        if let idx = next.firstIndex(of: name) {
            next.remove(at: idx)
        } else {
            guard next.count < maxCount else { return }
            next.append(name)
        }
        manager.updatePinnedShortcuts(id: item.id, shortcuts: next.isEmpty ? nil : next)
    }
}

private struct ShortcutsEditorGridTile: View {
    let name: String
    let selectionOrder: Int?
    let isSelected: Bool
    let isDisabled: Bool
    let accentColor: Color
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(isSelected ? accentColor : Color.white.opacity(0.10))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isSelected ? 0.28 : 0.10), lineWidth: 0.5)
                        )
                        .frame(width: 20, height: 20)

                    if let order = selectionOrder {
                        Text("\(order)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.82))
                    }
                }

                Text(name)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.74))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.85))
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(isHovered ? 0.20 : 0.15)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.10 : 0.05)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(isSelected ? 0.30 : (isHovered && !isDisabled ? 0.16 : 0.08)),
                                lineWidth: 0.5
                            )
                    )
            )
            .opacity(isDisabled && !isSelected ? 0.36 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering && !isDisabled)
        }
        .onDisappear {
            isHovered = false
        }
    }
}
