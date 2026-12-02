//
//  ControlCenterEditorPopupsView.swift
//  DynamicNotch
//
//  Edit-mode cluster customize badge, Connectivity Cluster editor popup, and Shortcuts editor popup.
//

import SwiftUI
import AppKit

// MARK: - Edit Mode Connectivity Cluster Badge & Liquid Glass In-Place Editor Popup

struct ControlCenterEditClusterBadge: View {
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

struct ControlCenterConnectivityEditorPopup: View {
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
            ControlCenterPopupBackdrop(
                cornerRadius: 22,
                accentColor: ControlModuleKind.connectivityCluster.accentColor,
                size: popupSize
            )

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
                AppleTintedCapsuleButton(
                    title: "Sıfırla",
                    role: .neutral,
                    size: .micro,
                    fillsWidth: false
                ) {
                    manager.updateConnectivityItems(id: item.id, items: defaultControls)
                }
                .onHover { hovering in
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }
                .onDisappear {
                    LiquidGlassSliderCursor.resetIfPointingHand()
                }
            }

            ControlCenterPopupCircleButton(isHovered: $isHoveringClose, action: onDismiss)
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

struct ConnectivityEditorGridTile: View {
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

struct ControlCenterShortcutsEditorPopup: View {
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
            ControlCenterPopupBackdrop(
                cornerRadius: 22,
                accentColor: ControlModuleKind.shortcuts.accentColor,
                size: popupSize
            )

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
                AppleTintedCapsuleButton(
                    title: "Otomatik",
                    role: .neutral,
                    size: .micro,
                    fillsWidth: false
                ) {
                    manager.updatePinnedShortcuts(id: item.id, shortcuts: nil)
                }
                .help("Otomatik kestirme listesine döndür")
                .onHover { hovering in
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }
                .onDisappear {
                    LiquidGlassSliderCursor.resetIfPointingHand()
                }
            }

            ControlCenterPopupCircleButton(
                systemImage: "arrow.clockwise",
                isHovered: $isHoveringRefresh,
                helpText: "Kestirmeler listesini yenile"
            ) {
                shortcutsManager.loadShortcutsIfNeeded(force: true)
            }

            ControlCenterPopupCircleButton(isHovered: $isHoveringClose, action: onDismiss)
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
                    AppleTintedCapsuleButton(
                        title: "Yenile",
                        systemImage: "arrow.clockwise",
                        role: .neutral,
                        size: .mini,
                        fillsWidth: false
                    ) {
                        shortcutsManager.loadShortcutsIfNeeded(force: true)
                    }

                    AppleTintedCapsuleButton(
                        title: "Kestirmeler'i Aç",
                        systemImage: "arrow.up.forward.app",
                        role: .primary,
                        size: .mini,
                        fillsWidth: false
                    ) {
                        shortcutsManager.openShortcutsApp()
                    }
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

struct ShortcutsEditorGridTile: View {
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
