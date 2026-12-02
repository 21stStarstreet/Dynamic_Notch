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
    @Environment(\.isNotchContentVisible) private var isParentContentVisible

    // Active drag / resize / slider tracking state
    @State private var activeGestureItemID: UUID? = nil
    @State private var enteredEditModeAt: Date = .distantPast

    @State private var dragState: ActiveDragState? = nil
    @State private var resizeState: ActiveResizeState? = nil
    @State private var previewItemsByID: [UUID: ControlCenterItem]? = nil
    @State private var activeSliderPopup: ActiveSliderPopup? = nil
    @State private var isSliderPopupExpanded: Bool = false
    @State private var popupTransitionToken: Int = 0
    @State private var editingConnectivityItemID: UUID? = nil
    @State private var editingShortcutsItemID: UUID? = nil

    struct ActiveDragState: Equatable {
        let itemID: UUID
        var translation: CGSize
        var snappedCol: Int
        var snappedRow: Int
    }

    struct ActiveResizeState: Equatable {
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
                    .environment(\.isNotchContentVisible, isParentContentVisible && !hasActivePopupOverlay)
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
        .environment(\.controlCenterUseBlackIconBackgrounds, manager.useBlackIconBackgrounds)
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
                AppleTintedCapsuleButton(
                    title: "Denetim Ekle",
                    systemImage: "plus",
                    role: .neutral,
                    size: .micro,
                    fillsWidth: false
                ) {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                        manager.isCatalogPresented = true
                    }
                }
                .help("Yeni denetim ve boyut ekle")

                // Reset Layout Button
                AppleTintedIconCircleButton(
                    systemImage: "arrow.counterclockwise",
                    role: .neutral,
                    diameter: 24,
                    iconSize: 10
                ) {
                    manager.resetToDefaults()
                }
                .help("Varsayılan yatay çentik düzenine sıfırla")

                // Export / Import Layout Menu Button
                Menu {
                    layoutTransferMenuItems()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.12))
                        )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Düzeni dışa veya içe aktar")

                // Icon Background Style Toggle ("Siyah İkon" / "Renkli İkon")
                AppleTintedCapsuleCustomButton(
                    title: manager.useBlackIconBackgrounds ? "Siyah İkon" : "Renkli İkon",
                    role: .neutral,
                    size: .micro,
                    fillsWidth: false,
                    hasLeadingIcon: true,
                    leadingIcon: {
                        Circle()
                            .fill(manager.useBlackIconBackgrounds ? Color.black : Color.notchBlue)
                            .frame(width: 9, height: 9)
                    },
                    action: {
                        manager.toggleBlackIconBackgrounds()
                    }
                )
                .help(manager.useBlackIconBackgrounds ? "İkon arkaplanlarını canlı Apple renklerine döndür" : "İkon arkaplanlarını düz siyah yap")

                Spacer()

                // Bitti Done Pill
                AppleTintedCapsuleButton(
                    title: "Bitti",
                    systemImage: "checkmark",
                    role: .primary,
                    size: .micro,
                    fillsWidth: false
                ) {
                    manager.exitEditMode()
                }
                .help("Düzenleme modundan çık")
            } else {
                // Quick Add (+)
                ToolbarIconButton(
                    systemImage: "plus",
                    iconSize: 10,
                    size: 22,
                    idleFillOpacity: 0.06,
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
               let item = previewItemsByID?[drag.itemID] ?? manager.items.first(where: { $0.id == drag.itemID }) {
                let targetCol = previewItemsByID != nil ? item.col : drag.snappedCol
                let targetRow = previewItemsByID != nil ? item.row : drag.snappedRow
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
                      let item = previewItemsByID?[resize.itemID] ?? manager.items.first(where: { $0.id == resize.itemID }) {
                let coord = previewItemsByID != nil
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
        let previewItem = previewItemsByID?[item.id]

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
                previewItemsByID = nil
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
                previewItemsByID = nil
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
                tileContextMenu(for: item)
            }
        )
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func tileContextMenu(for item: ControlCenterItem) -> some View {
        let hasSizeMenu = item.kind.supportedSizes.count > 1
        let hasCustomizer = (item.kind == .connectivityCluster || item.kind == .shortcuts)

        if hasSizeMenu {
            Menu {
                ForEach(item.kind.supportedSizes) { size in
                    Button {
                        manager.resizeItem(id: item.id, to: size, maxColumns: manager.occupiedColumnCount)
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
        }

        moduleCustomizerMenuItems(for: item)

        if hasSizeMenu || hasCustomizer {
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

        Menu {
            layoutTransferMenuItems()
        } label: {
            Label("Düzeni Paylaş / Aktar", systemImage: "square.and.arrow.up.on.square")
        }

        Button {
            manager.resetToDefaults()
        } label: {
            Label("Varsayılanlara Sıfırla", systemImage: "arrow.counterclockwise")
        }
    }

    @ViewBuilder
    private func layoutTransferMenuItems() -> some View {
        Button {
            manager.exportLayoutToFile()
        } label: {
            Label("Düzeni Dışa Aktar (.json)...", systemImage: "square.and.arrow.up")
        }

        Button {
            manager.importLayoutFromFile()
        } label: {
            Label("Düzeni İçe Aktar (.json)...", systemImage: "square.and.arrow.down")
        }

        Divider()

        Button {
            manager.copyLayoutToClipboard()
        } label: {
            Label("Düzeni Panoya Kopyala", systemImage: "doc.on.doc")
        }

        Button {
            manager.importLayoutFromClipboard()
        } label: {
            Label("Panodan Düzen Yükle", systemImage: "doc.on.clipboard")
        }
    }

    @ViewBuilder
    private func moduleCustomizerMenuItems(for item: ControlCenterItem) -> some View {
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
        previewItemsByID = Dictionary(uniqueKeysWithValues: nextPreview.map { ($0.id, $0) })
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
        previewItemsByID = nil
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
