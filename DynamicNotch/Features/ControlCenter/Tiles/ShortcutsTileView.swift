//
//  ShortcutsTileView.swift
//  DynamicNotch
//
//  Apple Shortcuts launcher Control Center tile and header customize button.
//

import SwiftUI
import AppKit

// MARK: - Shortcuts Launcher Tile

struct ShortcutsHeaderCustomizeButton: View {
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

struct ShortcutsTileContent: View {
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
