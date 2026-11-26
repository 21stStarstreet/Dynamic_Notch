//
//  ControlGridLayoutEngine.swift
//  DynamicNotch
//
//  Pure coordinate collision, atomic swap, neighbor reflow, and resize engine
//  for the single-page 4-column iOS 26 Control Center grid.
//

import Foundation
import CoreGraphics

enum ControlGridLayoutEngine {

    static let minimumColumnCount: Int = 6
    static let maximumColumnCount: Int = 12
    static let columnCount: Int = 6

    // MARK: - Geometry Queries

    static func occupiedColumnCount(in items: [ControlCenterItem]) -> Int {
        let maxOccupied = items.map { $0.col + $0.colSpan }.max() ?? minimumColumnCount
        return max(minimumColumnCount, min(maximumColumnCount, maxOccupied))
    }

    static func occupiedRowCount(in items: [ControlCenterItem]) -> Int {
        max(1, items.map { $0.row + $0.rowSpan }.max() ?? 1)
    }

    static func clampedColumn(_ col: Int, colSpan: Int, columnCount: Int = maximumColumnCount) -> Int {
        let effectiveCols = max(minimumColumnCount, min(maximumColumnCount, columnCount))
        return max(0, min(max(0, effectiveCols - colSpan), col))
    }

    static func itemFrame(
        for item: ControlCenterItem,
        cellSize: CGFloat,
        spacing: CGFloat
    ) -> CGRect {
        itemFrame(
            col: item.col,
            row: item.row,
            colSpan: item.colSpan,
            rowSpan: item.rowSpan,
            cellSize: cellSize,
            spacing: spacing
        )
    }

    static func itemFrame(
        col: Int,
        row: Int,
        colSpan: Int,
        rowSpan: Int,
        cellSize: CGFloat,
        spacing: CGFloat
    ) -> CGRect {
        let x = CGFloat(col) * (cellSize + spacing)
        let y = CGFloat(row) * (cellSize + spacing)
        let w = CGFloat(colSpan) * cellSize + CGFloat(max(0, colSpan - 1)) * spacing
        let h = CGFloat(rowSpan) * cellSize + CGFloat(max(0, rowSpan - 1)) * spacing
        return CGRect(x: x, y: y, width: w, height: h)
    }

    static func targetCoordinate(
        forProposedOrigin origin: CGPoint,
        colSpan: Int,
        rowSpan: Int,
        maxCol: Int,
        maxRow: Int,
        cellSize: CGFloat,
        spacing: CGFloat
    ) -> (col: Int, row: Int) {
        let step = cellSize + spacing
        let rawCol = Int(round(origin.x / step))
        let rawRow = Int(round(origin.y / step))
        return (
            col: max(0, min(max(0, maxCol), rawCol)),
            row: max(0, min(max(0, maxRow), rawRow))
        )
    }

    // MARK: - Collision & Slot Discovery

    static func firstAvailableSlot(
        for size: ControlGridSize,
        in existing: [ControlCenterItem],
        columnCount: Int? = nil,
        excluding excludedID: UUID? = nil,
        startingAtRow minRow: Int = 0
    ) -> (col: Int, row: Int) {
        let filtered = existing.filter { $0.id != excludedID }
        let activeCols = max(
            size.colSpan,
            max(minimumColumnCount, min(maximumColumnCount, columnCount ?? occupiedColumnCount(in: filtered)))
        )
        let maxSearchRow = max(occupiedRowCount(in: filtered) + 12, minRow + 12)
        let startRow = max(0, minRow)

        for r in startRow...maxSearchRow {
            for c in 0...max(0, activeCols - size.colSpan) {
                let candidate = GridCellRect(col: c, row: r, colSpan: size.colSpan, rowSpan: size.rowSpan)
                if !filtered.contains(where: { $0.gridRect.intersects(candidate) }) {
                    return (c, r)
                }
            }
        }
        return (0, occupiedRowCount(in: filtered))
    }

    static func fitsWithoutCollision(
        rect: GridCellRect,
        in existing: [ControlCenterItem],
        maxColumns: Int = maximumColumnCount,
        excluding excludedIDs: Set<UUID> = []
    ) -> Bool {
        let effectiveCols = max(minimumColumnCount, min(maximumColumnCount, maxColumns))
        guard rect.col >= 0, rect.row >= 0, rect.maxCol <= effectiveCols else { return false }
        return !existing.contains { item in
            !excludedIDs.contains(item.id) && item.gridRect.intersects(rect)
        }
    }

    // MARK: - Move (Drag & Drop with Atomic Swap or Neighbor Reflow)

    static func moveItem(
        id: UUID,
        toCol rawCol: Int,
        toRow rawRow: Int,
        maxColumns: Int = maximumColumnCount,
        in items: [ControlCenterItem]
    ) -> [ControlCenterItem] {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return items }

        let moving = items[index]
        let targetCol = clampedColumn(rawCol, colSpan: moving.colSpan, columnCount: maxColumns)
        let targetRow = max(0, rawRow)

        if moving.col == targetCol && moving.row == targetRow {
            return items
        }

        let oldRect = moving.gridRect
        let targetRect = GridCellRect(
            col: targetCol,
            row: targetRow,
            colSpan: moving.colSpan,
            rowSpan: moving.rowSpan
        )

        var others = items
        others.remove(at: index)

        let collidingIndices = others.indices.filter { others[$0].gridRect.intersects(targetRect) }

        // 1. Clean empty drop -> keep all other items anchored in their exact positions (iOS 26 free placement)
        if collidingIndices.isEmpty {
            var updated = others
            var placed = moving
            placed.col = targetCol
            placed.row = targetRow
            updated.insert(placed, at: index)
            return updated
        }

        // 2. Single collider with matching dimensions -> Atomic 1:1 Swap if oldRect is free
        if collidingIndices.count == 1 {
            let colIdx = collidingIndices[0]
            let collider = others[colIdx]
            if collider.colSpan == moving.colSpan &&
               collider.rowSpan == moving.rowSpan &&
               fitsWithoutCollision(rect: oldRect, in: others, maxColumns: maxColumns, excluding: [collider.id]) {
                var updated = others
                var swappedCollider = collider
                swappedCollider.col = oldRect.col
                swappedCollider.row = oldRect.row
                updated[colIdx] = swappedCollider

                var placed = moving
                placed.col = targetCol
                placed.row = targetRow
                updated.insert(placed, at: min(index, updated.count))
                return updated
            }
        }

        // 3. Multi-item / Asymmetric Collision -> Place moving item cleanly, then relocate displaced items
        var settled = others.filter { !$0.gridRect.intersects(targetRect) }
        var displaced = others
            .filter { $0.gridRect.intersects(targetRect) }
            .sorted {
                if $0.row != $1.row { return $0.row < $1.row }
                return $0.col < $1.col
            }

        var placedMoving = moving
        placedMoving.col = targetCol
        placedMoving.row = targetRow
        settled.append(placedMoving)

        let activeCols = max(occupiedColumnCount(in: settled), minimumColumnCount)

        // If any single displaced item cleanly fits into the hole just vacated by `moving`, put it there first
        for idx in displaced.indices {
            var candidateItem = displaced[idx]
            let candidateRect = GridCellRect(
                col: clampedColumn(oldRect.col, colSpan: candidateItem.colSpan, columnCount: activeCols),
                row: oldRect.row,
                colSpan: candidateItem.colSpan,
                rowSpan: candidateItem.rowSpan
            )
            if candidateItem.colSpan <= oldRect.colSpan &&
               candidateItem.rowSpan <= oldRect.rowSpan &&
               fitsWithoutCollision(rect: candidateRect, in: settled, maxColumns: activeCols) {
                candidateItem.col = candidateRect.col
                candidateItem.row = candidateRect.row
                settled.append(candidateItem)
                displaced.remove(at: idx)
                break
            }
        }

        // Remaining displaced items cascade neatly within activeCols
        for var item in displaced {
            let slot = nearestAvailableSlot(
                for: item.gridSize,
                preferredCol: item.col,
                startingAtRow: item.row,
                columnCount: activeCols,
                in: settled
            )
            item.col = slot.col
            item.row = slot.row
            settled.append(item)
        }

        return sortStableByOrigin(settled)
    }

    // MARK: - Resize (Corner Curved Handle or Context Menu with Reflow)

    static func resolvedResizeCoordinate(
        for item: ControlCenterItem,
        to targetSize: ControlGridSize,
        maxColumns: Int = maximumColumnCount
    ) -> (col: Int, row: Int) {
        let clampedCol = clampedColumn(item.col, colSpan: targetSize.colSpan, columnCount: maxColumns)
        return (clampedCol, max(0, item.row))
    }

    static func resizeItem(
        id: UUID,
        to targetSize: ControlGridSize,
        maxColumns: Int = maximumColumnCount,
        in items: [ControlCenterItem]
    ) -> [ControlCenterItem] {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return items }
        var target = items[index]
        guard target.kind.supportedSizes.contains(targetSize) else { return items }

        let oldSize = target.gridSize
        if oldSize == targetSize { return items }

        let origin = resolvedResizeCoordinate(for: target, to: targetSize, maxColumns: maxColumns)
        target.col = origin.col
        target.row = origin.row
        target.colSpan = targetSize.colSpan
        target.rowSpan = targetSize.rowSpan

        var remaining = items
        remaining.remove(at: index)

        let targetRect = target.gridRect
        let colliders = remaining
            .filter { $0.gridRect.intersects(targetRect) }
            .sorted {
                if $0.row != $1.row { return $0.row < $1.row }
                return $0.col < $1.col
            }

        var settled = remaining.filter { !$0.gridRect.intersects(targetRect) }
        settled.append(target)

        let activeCols = max(occupiedColumnCount(in: settled), minimumColumnCount)

        for var collider in colliders {
            let slot = nearestAvailableSlot(
                for: collider.gridSize,
                preferredCol: collider.col,
                startingAtRow: collider.row,
                columnCount: activeCols,
                in: settled
            )
            collider.col = slot.col
            collider.row = slot.row
            settled.append(collider)
        }

        return sortStableByOrigin(settled)
    }

    // MARK: - Add & Normalize

    static func addItem(
        kind: ControlModuleKind,
        size rawSize: ControlGridSize? = nil,
        connectivityItems: [ConnectivityControlKind]? = nil,
        pinnedShortcuts: [String]? = nil,
        in items: [ControlCenterItem]
    ) -> (items: [ControlCenterItem], added: ControlCenterItem) {
        let size: ControlGridSize
        if let rawSize, kind.supportedSizes.contains(rawSize) {
            size = rawSize
        } else {
            size = kind.defaultSize
        }

        let resolvedConnectivityItems: [ConnectivityControlKind]? = {
            guard kind == .connectivityCluster, let connectivityItems else { return nil }
            let normalized = ConnectivityControlKind.normalized(connectivityItems, for: size)
            return normalized == ConnectivityControlKind.defaultItems(for: size) ? nil : normalized
        }()

        let resolvedPinnedShortcuts: [String]? = {
            guard kind == .shortcuts, let pinnedShortcuts else { return nil }
            var seen = Set<String>()
            let cleaned = pinnedShortcuts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }
            return cleaned.isEmpty ? nil : cleaned
        }()

        let currentCols = occupiedColumnCount(in: items)
        let slot = firstAvailableSlot(for: size, in: items, columnCount: currentCols, startingAtRow: 0)
        let newItem = ControlCenterItem(
            kind: kind,
            col: slot.col,
            row: slot.row,
            size: size,
            connectivityItems: resolvedConnectivityItems,
            pinnedShortcuts: resolvedPinnedShortcuts
        )
        var updated = items
        updated.append(newItem)
        return (sortStableByOrigin(updated), newItem)
    }

    static func normalize(_ items: [ControlCenterItem]) -> [ControlCenterItem] {
        var settled: [ControlCenterItem] = []

        for var item in items {
            let validSize = item.kind.supportedSizes.contains(item.gridSize)
                ? item.gridSize
                : item.kind.defaultSize
            item.colSpan = validSize.colSpan
            item.rowSpan = validSize.rowSpan
            item.col = clampedColumn(item.col, colSpan: item.colSpan, columnCount: maximumColumnCount)
            item.row = max(0, item.row)

            if fitsWithoutCollision(rect: item.gridRect, in: settled, maxColumns: maximumColumnCount) {
                settled.append(item)
            } else {
                let activeCols = max(occupiedColumnCount(in: settled), item.col + item.colSpan)
                let fallback = nearestAvailableSlot(
                    for: validSize,
                    preferredCol: item.col,
                    startingAtRow: item.row,
                    columnCount: activeCols,
                    in: settled
                )
                item.col = fallback.col
                item.row = fallback.row
                settled.append(item)
            }
        }

        return sortStableByOrigin(settled)
    }

    // MARK: - Private Helpers

    private static func nearestAvailableSlot(
        for size: ControlGridSize,
        preferredCol: Int,
        startingAtRow startRow: Int,
        columnCount: Int,
        in existing: [ControlCenterItem]
    ) -> (col: Int, row: Int) {
        let effectiveCols = max(size.colSpan, max(minimumColumnCount, min(maximumColumnCount, columnCount)))
        let clampedPrefCol = clampedColumn(preferredCol, colSpan: size.colSpan, columnCount: effectiveCols)
        let baseRow = max(0, startRow)
        let maxRow = max(occupiedRowCount(in: existing) + 12, baseRow + 12)

        for r in baseRow...maxRow {
            // Prefer columns closest to preferredCol on the same row first
            let candidateCols = (0...max(0, effectiveCols - size.colSpan)).sorted { c1, c2 in
                let d1 = abs(c1 - clampedPrefCol)
                let d2 = abs(c2 - clampedPrefCol)
                if d1 != d2 { return d1 < d2 }
                return c1 < c2
            }
            for c in candidateCols {
                let rect = GridCellRect(col: c, row: r, colSpan: size.colSpan, rowSpan: size.rowSpan)
                if fitsWithoutCollision(rect: rect, in: existing, maxColumns: effectiveCols) {
                    return (c, r)
                }
            }
        }
        return firstAvailableSlot(for: size, in: existing, columnCount: effectiveCols)
    }

    private static func sortStableByOrigin(_ items: [ControlCenterItem]) -> [ControlCenterItem] {
        items.sorted { lhs, rhs in
            if lhs.row != rhs.row { return lhs.row < rhs.row }
            if lhs.col != rhs.col { return lhs.col < rhs.col }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
