// QuickActionMenuGeometryEngine.swift
// DynamicNotch / Core / Window
//
// Quick Action Menu / iOS 26 Control Center Geometry Engine (Concentric Dynamic Bounds)

import AppKit

@MainActor
struct QuickActionMenuMetrics {
    let cellSize: CGFloat
    let gridSpacing: CGFloat
    let columnCount: Int
    let rowCount: Int
    let gridWidth: CGFloat
    let gridViewportWidth: CGFloat
    let needsHorizontalScroll: Bool
    let gridContentHeight: CGFloat
    let gridViewportHeight: CGFloat
    let needsVerticalScroll: Bool
    let horizontalInnerPadding: CGFloat
    let headerAreaHeight: CGFloat
    let bottomInnerPadding: CGFloat
    let outerBottomCornerRadius: CGFloat
    let boxSize: CGFloat // Legacy alias for spaces subpanel width/height
    let bodyWidth: CGFloat
    let horizontalPadding: CGFloat
    let topCutoutHeight: CGFloat
    let usesNotchLevelToolbar: Bool
    let topClearanceBelowCutout: CGFloat
    let floatingTopPadding: CGFloat
    let bottomPadding: CGFloat
    let totalBodyWidth: CGFloat
    let totalBodyHeight: CGFloat
    let floatingBodyHeight: CGFloat

    var totalPanelHeight: CGFloat {
        topCutoutHeight + totalBodyHeight
    }
}

@MainActor
struct QuickActionMenuGeometryEngine {

    /// iOS 26 1x1 cell dimension (56 x 56 pt) & 10pt grid spacing.
    static let standardCellSize: CGFloat = 56.0
    static let gridSpacing: CGFloat = 10.0
    static let baseColumnCount: Int = 6
    static let minimumGridWidth: CGFloat = CGFloat(baseColumnCount) * standardCellSize + CGFloat(baseColumnCount - 1) * gridSpacing // 386.0 pt
    static let innerSideMargin: CGFloat = 16.0
    static let outerBottomCornerRadius: CGFloat = 40.0 // 24pt (2x2 corner) + 16pt inset = exact concentricity

    /// Standard Apple Control Center squircle icon dimension (kept for catalog compatibility)
    static let standardIconSize: CGFloat = 46.0

    /// Computes full dynamic geometry, margins, and proportional spacing using the active target screen.
    static func calculate(
        itemCount: Int = 8,
        pageCount: Int = 1
    ) -> QuickActionMenuMetrics {
        calculate(screen: ScreenHelper.targetScreen, itemCount: itemCount, pageCount: pageCount)
    }

    /// Computes full dynamic geometry, margins, and proportional spacing for an explicit screen.
    static func calculate(
        screen: NSScreen,
        itemCount: Int = 8,
        pageCount: Int = 1
    ) -> QuickActionMenuMetrics {
        let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
        let manager = ControlCenterManager.shared
        let viewModel = NotchViewModel.shared
        let isShowingSpaces = viewModel?.isShowingSpacesSubpanel ?? false
        let isShowingCatalog = manager.isCatalogPresented
        let isEditMode = manager.isEditMode

        let topEarRadius: CGFloat = 14.0
        let topCutoutHeight: CGFloat = isFloating ? 0.0 : NotchPositionCalculator.effectiveNotchHeight(for: screen)
        let usesNotchLevelToolbar: Bool = !isFloating && !isEditMode && !isShowingCatalog && !isShowingSpaces
        let topClearanceBelowCutout: CGFloat = isFloating ? 12.0 : (usesNotchLevelToolbar ? 6.0 : 8.0)
        let headerBarHeight: CGFloat = usesNotchLevelToolbar ? 0.0 : (isEditMode ? 32.0 : 26.0)
        let headerBottomSpacing: CGFloat = usesNotchLevelToolbar ? 0.0 : 6.0
        let headerAreaHeight: CGFloat = topClearanceBelowCutout + headerBarHeight + headerBottomSpacing
        let bottomInnerPadding: CGFloat = innerSideMargin // 16.0 pt

        let cols = max(ControlGridLayoutEngine.minimumColumnCount, manager.occupiedColumnCount)
        let rows = max(1, manager.occupiedRowCount)

        let rawGridWidth = CGFloat(cols) * standardCellSize + CGFloat(max(0, cols - 1)) * gridSpacing
        let rawGridHeight = CGFloat(rows) * standardCellSize + CGFloat(max(0, rows - 1)) * gridSpacing

        let canvasWidth = NotchPositionCalculator.fixedCanvasFrame(for: screen).width
        let maxPanelWidthFromScreen = min(screen.visibleFrame.width * 0.68, canvasWidth - 24.0)
        let chromeHorizontalOverhead = (isFloating ? 0.0 : (topEarRadius * 2.0)) + (innerSideMargin * 2.0)
        let maxGridViewportWidth = max(minimumGridWidth, floor(maxPanelWidthFromScreen - chromeHorizontalOverhead))

        let cutoutHeight = isFloating ? NotchPositionCalculator.floatingTopOffset(for: screen) : NotchPositionCalculator.effectiveNotchHeight(for: screen)
        let maxTotalHeightFromScreen = min(max(screen.visibleFrame.height * 0.56, 390.0), 540.0)
        let maxGridViewportHeight = max(220.0, floor(maxTotalHeightFromScreen - cutoutHeight - headerAreaHeight - bottomInnerPadding))

        let gridViewportWidth: CGFloat
        let needsHorizontalScroll: Bool
        let gridViewportHeight: CGFloat
        let needsVerticalScroll: Bool
        let bodyWidth: CGFloat
        let totalBodyHeight: CGFloat

        if isShowingSpaces {
            let spacesGridW: CGFloat = 254.0
            gridViewportWidth = spacesGridW
            needsHorizontalScroll = false
            gridViewportHeight = 220.0
            needsVerticalScroll = false
            bodyWidth = spacesGridW + (innerSideMargin * 2.0)
            totalBodyHeight = 304.0
        } else if isShowingCatalog {
            let catalogBodyW = max(440.0, min(520.0, maxGridViewportWidth + (innerSideMargin * 2.0)))
            let catalogBodyH = min(386.0, max(320.0, floor(maxTotalHeightFromScreen - cutoutHeight)))
            gridViewportWidth = catalogBodyW - (innerSideMargin * 2.0)
            needsHorizontalScroll = false
            gridViewportHeight = max(240.0, catalogBodyH - headerAreaHeight - bottomInnerPadding)
            needsVerticalScroll = false
            bodyWidth = catalogBodyW
            totalBodyHeight = catalogBodyH
        } else {
            needsHorizontalScroll = rawGridWidth > (maxGridViewportWidth + 1.0)
            gridViewportWidth = min(rawGridWidth, maxGridViewportWidth)
            needsVerticalScroll = rawGridHeight > (maxGridViewportHeight + 1.0)
            gridViewportHeight = min(rawGridHeight, maxGridViewportHeight)
            bodyWidth = gridViewportWidth + (innerSideMargin * 2.0)
            totalBodyHeight = headerAreaHeight + gridViewportHeight + bottomInnerPadding
        }

        let totalWidth: CGFloat = isFloating ? bodyWidth : (bodyWidth + (topEarRadius * 2.0))

        return QuickActionMenuMetrics(
            cellSize: standardCellSize,
            gridSpacing: gridSpacing,
            columnCount: cols,
            rowCount: rows,
            gridWidth: rawGridWidth,
            gridViewportWidth: gridViewportWidth,
            needsHorizontalScroll: needsHorizontalScroll,
            gridContentHeight: rawGridHeight,
            gridViewportHeight: gridViewportHeight,
            needsVerticalScroll: needsVerticalScroll,
            horizontalInnerPadding: innerSideMargin,
            headerAreaHeight: headerAreaHeight,
            bottomInnerPadding: bottomInnerPadding,
            outerBottomCornerRadius: outerBottomCornerRadius,
            boxSize: bodyWidth,
            bodyWidth: bodyWidth,
            horizontalPadding: isFloating ? 0.0 : topEarRadius,
            topCutoutHeight: topCutoutHeight,
            usesNotchLevelToolbar: usesNotchLevelToolbar,
            topClearanceBelowCutout: topClearanceBelowCutout,
            floatingTopPadding: 0.0,
            bottomPadding: bottomInnerPadding,
            totalBodyWidth: totalWidth,
            totalBodyHeight: totalBodyHeight,
            floatingBodyHeight: totalBodyHeight
        )
    }
}
