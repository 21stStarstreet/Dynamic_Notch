//
//  ControlCenterCatalogSizePicker.swift
//  DynamicNotch
//
//  Visual size picker stage, size pills, and connectivity/shortcuts customization chips for Control Center catalog.
//

import SwiftUI
import AppKit

// MARK: - One-Click Visual Size Picker Stage

struct CatalogSizePickerStage: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let useBlackIconBackgrounds: Bool
    @Binding var selectedSize: ControlGridSize
    @Binding var connectivityItems: [ConnectivityControlKind]
    @Binding var hasCustomizedConnectivityItems: Bool
    @Binding var pinnedShortcuts: [String]
    let onScrollZoneHover: (Bool) -> Void
    let onBack: () -> Void
    let onConfirmAdd: (ControlGridSize) -> Void

    @ObservedObject private var shortcutsManager = ShortcutsWidgetManager.shared
    @State private var isHoveringConfirm: Bool = false

    private var orderedSizes: [ControlGridSize] {
        ControlGridSize.allCases.filter { kind.supportedSizes.contains($0) }
    }

    private var isConnectivityCluster: Bool {
        kind == .connectivityCluster
    }

    private var isShortcutsWidget: Bool {
        kind == .shortcuts
    }

    private var hasSelectionStrip: Bool {
        isConnectivityCluster || isShortcutsWidget
    }

    private var maxConnectivityCount: Int {
        selectedSize.connectivityClusterMaxItems
    }

    private var maxShortcutsCount: Int {
        selectedSize.shortcutMaxItems
    }

    private var orderedConnectivityChoices: [ConnectivityControlKind] {
        let unselected = ConnectivityControlKind.allCases.filter { !connectivityItems.contains($0) }
        return connectivityItems + unselected
    }

    private var orderedShortcutChoices: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for name in pinnedShortcuts where seen.insert(name).inserted {
            result.append(name)
        }
        for name in shortcutsManager.shortcutNames where seen.insert(name).inserted {
            result.append(name)
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: hasSelectionStrip ? 7 : 10) {
            stageHeader

            previewArena

            sizeSelectorStrip

            if isConnectivityCluster {
                connectivityItemsStrip
            } else if isShortcutsWidget {
                shortcutsSelectionStrip
            }

            confirmButton
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if isShortcutsWidget {
                shortcutsManager.loadShortcutsIfNeeded()
            }
        }
        .onChange(of: selectedSize) { _, newSize in
            if isConnectivityCluster {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                    if !hasCustomizedConnectivityItems {
                        connectivityItems = ConnectivityControlKind.defaultItems(for: newSize)
                    } else if connectivityItems.count > newSize.connectivityClusterMaxItems {
                        connectivityItems = Array(connectivityItems.prefix(newSize.connectivityClusterMaxItems))
                    }
                }
            } else if isShortcutsWidget && pinnedShortcuts.count > newSize.shortcutMaxItems {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                    pinnedShortcuts = Array(pinnedShortcuts.prefix(newSize.shortcutMaxItems))
                }
            }
        }
        .onDisappear {
            isHoveringConfirm = false
            onScrollZoneHover(false)
        }
    }

    private var stageHeader: some View {
        HStack(spacing: 9) {
            CatalogCircleBackButton(helpText: "Galeriye Dön") {
                onBack()
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(kind.subtitle)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundColor(.white.opacity(0.48))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            CatalogPlacedBadge(placedCount: placedCount, showVerboseLabel: true)
        }
        .frame(height: 34)
    }

    private var previewArena: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.035))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                )

            CatalogProportionalPreviewTile(
                kind: kind,
                gridSize: selectedSize,
                useBlackIconBackgrounds: useBlackIconBackgrounds,
                connectivityItems: isConnectivityCluster ? connectivityItems : nil,
                pinnedShortcuts: isShortcutsWidget ? pinnedShortcuts : nil
            )
            .animation(.spring(response: 0.30, dampingFraction: 0.78), value: selectedSize)
            .animation(.spring(response: 0.28, dampingFraction: 0.80), value: connectivityItems)
            .animation(.spring(response: 0.28, dampingFraction: 0.80), value: pinnedShortcuts)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: hasSelectionStrip ? 102 : 118, maxHeight: hasSelectionStrip ? 118 : 156)
        .frame(maxHeight: .infinity)
    }

    private var sizeSelectorStrip: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Boyut")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.45))

                Spacer()

                Text(selectedSize.friendlyLabel)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.78))
                    .contentTransition(.numericText())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(orderedSizes) { size in
                        CatalogSizePillButton(
                            size: size,
                            isSelected: selectedSize == size
                        ) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                                selectedSize = size
                            }
                        }
                    }
                }
                .padding(.vertical, 1)
            }
            .onHover { hovering in
                onScrollZoneHover(hovering)
            }
        }
    }

    private var connectivityItemsStrip: some View {
        let defaultControls = ConnectivityControlKind.defaultItems(for: selectedSize)
        let isCustomized = connectivityItems != defaultControls

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Küme Öğeleri")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.45))

                if isCustomized {
                    AppleTintedCapsuleButton(
                        title: "Sıfırla",
                        role: .neutral,
                        size: .micro,
                        fillsWidth: false
                    ) {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                            hasCustomizedConnectivityItems = false
                            connectivityItems = defaultControls
                        }
                    }
                    .onHover { hovering in
                        LiquidGlassSliderCursor.setPointingHand(hovering)
                    }
                    .onDisappear {
                        LiquidGlassSliderCursor.resetIfPointingHand()
                    }
                }

                Spacer()

                Text("\(connectivityItems.count)/\(maxConnectivityCount)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.78))
                    .contentTransition(.numericText())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(orderedConnectivityChoices) { control in
                        let isSelected = connectivityItems.contains(control)
                        let canRemove = isSelected && connectivityItems.count > 1
                        let canAdd = !isSelected && connectivityItems.count < maxConnectivityCount
                        CatalogConnectivityControlChip(
                            control: control,
                            isSelected: isSelected,
                            isDisabled: isSelected ? !canRemove : !canAdd,
                            useBlackIconBackgrounds: useBlackIconBackgrounds,
                            helpText: chipHelpText(for: control, isSelected: isSelected, canRemove: canRemove, canAdd: canAdd)
                        ) {
                            toggleConnectivityControl(control)
                        }
                    }
                }
                .padding(.vertical, 1)
            }
            .onHover { hovering in
                onScrollZoneHover(hovering)
            }
        }
    }

    private func chipHelpText(
        for control: ConnectivityControlKind,
        isSelected: Bool,
        canRemove: Bool,
        canAdd: Bool
    ) -> String {
        if isSelected {
            return canRemove ? "\(control.title) öğesini kaldır" : "Kümede en az 1 öğe bulunmalı"
        } else {
            return canAdd ? "\(control.title) öğesini ekle" : "Bu boyut için en fazla \(maxConnectivityCount) öğe seçilebilir"
        }
    }

    private func toggleConnectivityControl(_ control: ConnectivityControlKind) {
        if let idx = connectivityItems.firstIndex(of: control) {
            guard connectivityItems.count > 1 else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                hasCustomizedConnectivityItems = true
                connectivityItems.remove(at: idx)
            }
        } else {
            guard connectivityItems.count < maxConnectivityCount else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                hasCustomizedConnectivityItems = true
                connectivityItems.append(control)
            }
        }
    }

    private var shortcutsSelectionStrip: some View {
        let choices = orderedShortcutChoices

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Gösterilecek Kestirmeler")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.45))

                if !pinnedShortcuts.isEmpty {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                            pinnedShortcuts = []
                        }
                    } label: {
                        Text("Sıfırla")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.78))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        LiquidGlassSliderCursor.setPointingHand(hovering)
                    }
                    .onDisappear {
                        LiquidGlassSliderCursor.resetIfPointingHand()
                    }
                }

                Spacer()

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    shortcutsManager.loadShortcutsIfNeeded(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.white.opacity(0.70))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Kestirmeler listesini yenile")
                .onHover { hovering in
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }

                Text("\(pinnedShortcuts.count)/\(maxShortcutsCount)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.78))
                    .contentTransition(.numericText())
            }

            if shortcutsManager.isLoading && choices.isEmpty {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Kestirmeler yükleniyor...")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                }
                .frame(height: 27, alignment: .leading)
            } else if choices.isEmpty {
                HStack(spacing: 6) {
                    Text("Kestirme bulunamadı · otomatik modda eklenecek")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.52))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(height: 27)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 5) {
                        ForEach(choices, id: \.self) { name in
                            let isSelected = pinnedShortcuts.contains(name)
                            let canAdd = !isSelected && pinnedShortcuts.count < maxShortcutsCount
                            CatalogShortcutChip(
                                name: name,
                                isSelected: isSelected,
                                isDisabled: !isSelected && !canAdd,
                                accentColor: ControlModuleKind.shortcuts.accentColor,
                                helpText: isSelected
                                    ? "\(name) öğesini kaldır"
                                    : (canAdd ? "\(name) kestirmesini seç" : "Bu boyut için en fazla \(maxShortcutsCount) kestirme seçilebilir")
                            ) {
                                togglePinnedShortcut(name)
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
                .onHover { hovering in
                    onScrollZoneHover(hovering)
                }
            }
        }
    }

    private func togglePinnedShortcut(_ name: String) {
        if let idx = pinnedShortcuts.firstIndex(of: name) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                _ = pinnedShortcuts.remove(at: idx)
            }
        } else {
            guard pinnedShortcuts.count < maxShortcutsCount else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                pinnedShortcuts.append(name)
            }
        }
    }

    private var confirmButton: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            onConfirmAdd(selectedSize)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                Text("Denetimi Ekle")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(isHoveringConfirm ? 0.92 : 1.0))
            )
        }
        .buttonStyle(CatalogCardPressStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHoveringConfirm = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
    }
}

struct CatalogConnectivityControlChip: View {
    let control: ConnectivityControlKind
    let isSelected: Bool
    let isDisabled: Bool
    let useBlackIconBackgrounds: Bool
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? (useBlackIconBackgrounds ? Color.black : control.accentColor)
                                : Color.white.opacity(0.10)
                        )
                        .frame(width: 16, height: 16)

                    Image(systemName: control.systemImage)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(control.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.78))
                    .lineLimit(1)

                if isSelected && !isDisabled {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.60))
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .frame(height: 26)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(isHovered ? 0.22 : 0.16)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.14 : 0.08)
                    )
            )
            .opacity(isDisabled && !isSelected ? 0.38 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(helpText)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering && !isDisabled)
        }
        .onDisappear {
            isHovered = false
        }
    }
}

struct CatalogShortcutChip: View {
    let name: String
    let isSelected: Bool
    let isDisabled: Bool
    let accentColor: Color
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(isSelected ? accentColor.opacity(0.24) : Color.white.opacity(0.10))
                        .frame(width: 16, height: 16)

                    Image(systemName: isSelected ? "checkmark" : "play.fill")
                        .font(.system(size: isSelected ? 7.5 : 6.5, weight: .bold))
                        .foregroundColor(isSelected ? accentColor : .white.opacity(0.85))
                }

                Text(name)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? accentColor : .white.opacity(0.78))
                    .lineLimit(1)

                if isSelected {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(accentColor.opacity(0.75))
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .frame(height: 26)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? accentColor.opacity(isHovered ? 0.30 : 0.22)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.14 : 0.08)
                    )
            )
            .opacity(isDisabled && !isSelected ? 0.38 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(helpText)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering && !isDisabled)
        }
        .onDisappear {
            isHovered = false
        }
    }
}

struct CatalogCircleBackButton: View {
    let helpText: String
    let action: () -> Void

    var body: some View {
        AppleTintedIconCircleButton(
            systemImage: "chevron.left",
            role: .neutral,
            diameter: 26,
            iconSize: 11,
            action: action
        )
        .onHover { hovering in
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
        .help(helpText)
    }
}

struct CatalogSizePillButton: View {
    let size: ControlGridSize
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    private let primaryBlue = AppleTintedCapsuleRole.primary.tintColor

    var body: some View {
        Button {
            action()
        } label: {
            Text(size.displayLabel)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(isSelected ? primaryBlue : .white.opacity(0.86))
                .padding(.horizontal, 13)
                .frame(height: 26)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isSelected
                                ? primaryBlue.opacity(isHovered ? 0.32 : 0.23)
                                : Color.white.opacity(isHovered ? 0.19 : 0.12)
                        )
                )
        }
        .buttonStyle(CatalogCardPressStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            isHovered = false
        }
    }
}

