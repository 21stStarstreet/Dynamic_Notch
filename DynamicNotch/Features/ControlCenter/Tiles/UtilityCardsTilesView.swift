//
//  UtilityCardsTilesView.swift
//  DynamicNotch
//
//  Keep Awake (Caffeinate), Appearance (Dark Mode & Night Shift), and Downloads tiles.
//

import SwiftUI
import AppKit

// MARK: - Keep Awake (Caffeinate) Tile

struct KeepAwakeTileContent: View {
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    @Environment(\.isNotchContentVisible) private var isNotchContentVisible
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
        if keepAwake.expiresAt != nil && isNotchContentVisible {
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
                liveKeepAwake: (gridSize != .w1h1 && keepAwake.expiresAt != nil) ? keepAwake : nil,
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
// MARK: - Appearance (Dark Mode & Night Shift) Tile

struct AppearanceTileContent: View {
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

struct DownloadsTileContent: View {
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

                            ProgressBarView(
                                progress: progress,
                                tint: Color(white: 0.96),
                                backgroundColor: Color.white.opacity(0.14),
                                isIndeterminate: false,
                                isPaused: true
                            )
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

                                ProgressBarView(
                                    progress: progress,
                                    tint: Color(white: 0.96),
                                    backgroundColor: Color.white.opacity(0.14),
                                    isIndeterminate: false,
                                    isPaused: true
                                )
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
