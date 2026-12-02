//
//  SpacesTileView.swift
//  DynamicNotch
//
//  Desktop Spaces multi-size Control Center tile using shared card header and horizontal bar primitives.
//

import SwiftUI
import AppKit

// MARK: - Spaces Live Multi-Size Tile

struct SpacesTileContent: View {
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
                AppleTileCardHeader(
                    icon: ControlModuleKind.spaces.systemImage,
                    title: "Masaüstüler",
                    subtitle: isSingleRow ? currentSpaceSubtitle : nil,
                    isCompactWidth: isCompactWidth,
                    showSubtitleOnCompact: false,
                    helpText: "Tüm masaüstüleri ve ekranları aç",
                    onExecute: onExecute
                )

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

        return AppleHorizontalBarShell(
            gridSize: gridSize,
            cellSize: cellSize,
            accentColor: ControlModuleKind.spaces.accentColor,
            icon: ControlModuleKind.spaces.systemImage,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            helpText: "Masaüstüleri ve Mission Control'ü Aç",
            onExecute: onExecute
        ) {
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

struct AppleSpaceHairlineSurface<ShapeType: InsettableShape>: View {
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

struct AppleSpaceButton<ShapeType: InsettableShape>: View {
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
