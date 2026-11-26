//
//  ControlCenterCatalogSheet.swift
//  DynamicNotch
//
//  Clean macOS Two-Pane Visual Control Gallery ("Denetim Ekle"):
//  Left category sidebar + right miniature visual widget previews & action tiles,
//  one-click smart placement, and right-click friendly size context menu.
//

import SwiftUI
import AppKit

struct ControlCenterCatalogSheet: View {

    @ObservedObject var manager: ControlCenterManager
    let viewModel: NotchViewModel
    let metrics: QuickActionMenuMetrics

    @State private var searchText: String = ""
    @State private var selectedCategory: ControlCenterCategory? = nil
    @State private var inspectingKind: ControlModuleKind? = nil
    @State private var selectedSize: ControlGridSize = .w1h1
    @State private var selectedConnectivityItems: [ConnectivityControlKind] = ConnectivityControlKind.defaultItems(for: .w2h2)
    @State private var hasCustomizedConnectivityItems: Bool = false
    @State private var selectedPinnedShortcuts: [String] = []
    @FocusState private var isSearchFocused: Bool

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool {
        !trimmedQuery.isEmpty
    }

    private var matchingModules: [ControlModuleKind] {
        ControlModuleKind.allCases.filter { kind in
            guard kind.isAvailableInCatalog else { return false }
            if isSearching {
                return kind.title.localizedCaseInsensitiveContains(trimmedQuery) ||
                       kind.subtitle.localizedCaseInsensitiveContains(trimmedQuery) ||
                       kind.category.rawValue.localizedCaseInsensitiveContains(trimmedQuery) ||
                       kind.category.sidebarTitle.localizedCaseInsensitiveContains(trimmedQuery)
            }
            if let cat = selectedCategory {
                return kind.category == cat
            }
            return true
        }
    }

    private func placedCount(for kind: ControlModuleKind) -> Int {
        manager.items.filter { $0.kind == kind }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.bottom, 8)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 0.5)

            twoPaneBody
                .padding(.top, 10)
        }
        .padding(.horizontal, metrics.horizontalInnerPadding)
        .padding(.top, metrics.topCutoutHeight + metrics.topClearanceBelowCutout)
        .padding(.bottom, metrics.bottomInnerPadding)
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .top)
        .onChange(of: isSearchFocused) { _, focused in
            viewModel.setKeyFocus(focused)
        }
        .onChange(of: searchText) { _, newValue in
            if !newValue.isEmpty && inspectingKind != nil {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    inspectingKind = nil
                }
            }
        }
        .onExitCommand {
            if inspectingKind != nil {
                returnToGallery()
            } else if !searchText.isEmpty {
                searchText = ""
            } else {
                closeCatalog()
            }
        }
        .onDisappear {
            isSearchFocused = false
            inspectingKind = nil
            viewModel.setKeyFocus(false)
            viewModel.setHoveringInteractiveScrollZone(false)
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }

    // MARK: - Minimal Single-Row Header Bar

    private var headerBar: some View {
        HStack(spacing: 10) {
            CatalogCircleBackButton(
                helpText: inspectingKind != nil ? "Galeriye Dön" : "Izgaraya Dön"
            ) {
                if inspectingKind != nil {
                    returnToGallery()
                } else {
                    closeCatalog()
                }
            }

            Text("Denetim Ekle")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.white)

            Spacer(minLength: 8)

            searchField
        }
        .frame(height: 30)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.48))

            TextField("Ara...", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white)
                .focused($isSearchFocused)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.50))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: 196, height: 28)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(isSearchFocused ? 0.34 : 0.10), lineWidth: 0.5)
                )
        )
        .contentShape(Capsule(style: .continuous))
        .onTapGesture {
            viewModel.setKeyFocus(true)
            isSearchFocused = true
        }
    }

    // MARK: - macOS Two-Pane Body

    private var twoPaneBody: some View {
        HStack(alignment: .top, spacing: 0) {
            categorySidebar
                .frame(width: 122)
                .padding(.trailing, 10)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 0.5)

            Group {
                if let activeKind = inspectingKind {
                    CatalogSizePickerStage(
                        kind: activeKind,
                        placedCount: placedCount(for: activeKind),
                        useBlackIconBackgrounds: manager.useBlackIconBackgrounds,
                        selectedSize: $selectedSize,
                        connectivityItems: $selectedConnectivityItems,
                        hasCustomizedConnectivityItems: $hasCustomizedConnectivityItems,
                        pinnedShortcuts: $selectedPinnedShortcuts,
                        onScrollZoneHover: { hovering in
                            viewModel.setHoveringInteractiveScrollZone(hovering)
                        },
                        onBack: {
                            returnToGallery()
                        },
                        onConfirmAdd: { chosenSize in
                            addAndClose(
                                kind: activeKind,
                                size: chosenSize,
                                connectivityItems: activeKind == .connectivityCluster ? selectedConnectivityItems : nil,
                                pinnedShortcuts: (activeKind == .shortcuts && !selectedPinnedShortcuts.isEmpty) ? selectedPinnedShortcuts : nil
                            )
                        }
                    )
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .trailing)),
                        removal: .opacity
                    ))
                } else {
                    galleryPane
                        .transition(.opacity)
                }
            }
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var categorySidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            CatalogSidebarRow(
                title: "Tümü",
                systemImage: "square.grid.2x2",
                isSelected: selectedCategory == nil || isSearching
            ) {
                selectCategory(nil)
            }

            ForEach(ControlCenterCategory.allCases) { category in
                CatalogSidebarRow(
                    title: category.sidebarTitle,
                    systemImage: category.systemImage,
                    isSelected: !isSearching && selectedCategory == category
                ) {
                    selectCategory(category)
                }
            }

            Spacer(minLength: 8)

            Text("Boyut seçmek için\nbir denetime tıkla")
                .font(.system(size: 9, weight: .regular))
                .foregroundColor(.white.opacity(0.30))
                .lineSpacing(2)
                .padding(.horizontal, 8)
                .padding(.bottom, 2)
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private var galleryPane: some View {
        Group {
            if matchingModules.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white.opacity(0.32))
                    Text("Eşleşen denetim yok")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.52))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scrollProxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 14) {
                            Color.clear
                                .frame(height: 0)
                                .id("galleryTop")

                            if !isSearching && selectedCategory == nil {
                                ForEach(ControlCenterCategory.allCases) { category in
                                    let categoryItems = matchingModules.filter { $0.category == category }
                                    if !categoryItems.isEmpty {
                                        gallerySection(title: category.sidebarTitle, items: categoryItems)
                                    }
                                }
                            } else {
                                if isSearching {
                                    Text("Arama Sonuçları")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.46))
                                        .padding(.bottom, -6)
                                }
                                galleryItemsGrid(for: matchingModules)
                            }
                        }
                        .padding(.top, 1)
                        .padding(.bottom, 4)
                    }
                    .onChange(of: selectedCategory) { _, _ in
                        withAnimation(.easeOut(duration: 0.16)) {
                            scrollProxy.scrollTo("galleryTop", anchor: .top)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onHover { hovering in
            viewModel.setHoveringInteractiveScrollZone(hovering)
        }
    }

    @ViewBuilder
    private func gallerySection(title: String, items: [ControlModuleKind]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.46))
                .padding(.leading, 2)

            galleryItemsGrid(for: items)
        }
    }

    @ViewBuilder
    private func galleryItemsGrid(for items: [ControlModuleKind]) -> some View {
        let richItems = items.filter(\.usesRichCatalogPreview)
        let compactItems = items.filter { !$0.usesRichCatalogPreview }

        VStack(alignment: .leading, spacing: 8) {
            if !richItems.isEmpty {
                let columnCount = richItems.count == 1 ? 1 : 2
                let richColumns = Array(repeating: GridItem(.flexible(), spacing: 9), count: columnCount)
                LazyVGrid(columns: richColumns, spacing: 9) {
                    ForEach(richItems) { kind in
                        CatalogRichWidgetCard(
                            kind: kind,
                            placedCount: placedCount(for: kind),
                            useBlackIconBackgrounds: manager.useBlackIconBackgrounds,
                            onInspect: {
                                inspectModule(kind)
                            },
                            onQuickAdd: {
                                addAndClose(kind: kind, size: kind.defaultSize)
                            }
                        )
                    }
                }
            }

            if !compactItems.isEmpty {
                let compactColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
                LazyVGrid(columns: compactColumns, spacing: 8) {
                    ForEach(compactItems) { kind in
                        CatalogActionIconTile(
                            kind: kind,
                            placedCount: placedCount(for: kind),
                            useBlackIconBackgrounds: manager.useBlackIconBackgrounds,
                            onInspect: {
                                inspectModule(kind)
                            },
                            onQuickAdd: {
                                addAndClose(kind: kind, size: kind.defaultSize)
                            }
                        )
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func selectCategory(_ category: ControlCenterCategory?) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        if !searchText.isEmpty {
            searchText = ""
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            inspectingKind = nil
            selectedCategory = category
        }
    }

    private func inspectModule(_ kind: ControlModuleKind) {
        viewModel.setHoveringInteractiveScrollZone(false)
        selectedSize = kind.defaultSize
        hasCustomizedConnectivityItems = false
        selectedConnectivityItems = ConnectivityControlKind.defaultItems(for: kind.defaultSize)
        selectedPinnedShortcuts = []
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            inspectingKind = kind
        }
    }

    private func returnToGallery() {
        viewModel.setHoveringInteractiveScrollZone(false)
        selectedPinnedShortcuts = []
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            inspectingKind = nil
        }
    }

    private func addAndClose(
        kind: ControlModuleKind,
        size: ControlGridSize,
        connectivityItems: [ConnectivityControlKind]? = nil,
        pinnedShortcuts: [String]? = nil
    ) {
        manager.addItem(
            kind: kind,
            size: size,
            connectivityItems: connectivityItems,
            pinnedShortcuts: pinnedShortcuts
        )
        closeCatalog()
    }

    private func closeCatalog() {
        isSearchFocused = false
        inspectingKind = nil
        selectedPinnedShortcuts = []
        viewModel.setKeyFocus(false)
        viewModel.setHoveringInteractiveScrollZone(false)
        LiquidGlassSliderCursor.resetIfPointingHand()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            manager.isCatalogPresented = false
        }
    }
}

// MARK: - Sidebar Category Row

private struct CatalogSidebarRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.56))
                    .frame(width: 15, alignment: .center)

                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.98 : 0.60))
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        Color.white.opacity(
                            isSelected ? 0.14 : (isHovered ? 0.07 : 0.0)
                        )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            isHovered = false
        }
    }
}

// MARK: - Shared Catalog Card Container, Badges & Mini Previews

private struct CatalogCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

private struct CatalogPlacedBadge: View {
    let placedCount: Int
    var showVerboseLabel: Bool = false

    var body: some View {
        if showVerboseLabel && placedCount > 0 {
            Text(placedCount > 1 ? "×\(placedCount) Eklendi" : "Eklendi")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.76))
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.10))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                        )
                )
        } else if placedCount > 1 {
            Text("×\(placedCount)")
                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.86))
                .padding(.horizontal, 5)
                .frame(height: 16)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.14))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                        )
                )
        } else if placedCount == 1 {
            Image(systemName: "checkmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(.white.opacity(0.84))
                .frame(width: 16, height: 16)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.14))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                        )
                )
        }
    }
}

private struct MiniConnectivityOrb: View {
    let symbol: String
    let color: Color
    let diameter: CGFloat
    let iconSize: CGFloat
    let useBlackIconBackgrounds: Bool

    var body: some View {
        Circle()
            .fill(useBlackIconBackgrounds ? Color.black : color)
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            )
            .frame(width: diameter, height: diameter)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundColor(.white)
            )
    }
}

private struct MiniBatteryRing: View {
    let accentColor: Color
    let diameter: CGFloat
    let strokeWidth: CGFloat
    let boltSize: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.14), lineWidth: strokeWidth)
            Circle()
                .trim(from: 0, to: 0.78)
                .stroke(accentColor, style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "bolt.fill")
                .font(.system(size: boltSize, weight: .bold))
                .foregroundColor(accentColor)
        }
        .frame(width: diameter, height: diameter)
    }
}

private struct MiniLiquidGlassScrubber: View {
    let tint: Color
    var axis: LiquidGlassSliderAxis = .horizontal
    var trackLength: CGFloat = 72
    var fraction: CGFloat = 0.68

    var body: some View {
        let clamped = min(max(fraction, 0.0), 1.0)
        if axis == .horizontal {
            let filled = trackLength * clamped
            let thumbW: CGFloat = 13
            let thumbOffset = max(0, min(trackLength - thumbW, filled - (thumbW / 2.0)))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.16))
                    .frame(width: trackLength, height: 3.5)

                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: max(3.5, thumbOffset + thumbW * 0.5), height: 3.5)

                miniThumb(width: thumbW, height: 9, startPoint: .leading, endPoint: .trailing)
                    .offset(x: thumbOffset)
            }
            .frame(width: trackLength, height: 11, alignment: .leading)
        } else {
            let filled = trackLength * clamped
            let thumbH: CGFloat = 13
            let thumbOffset = max(0, min(trackLength - thumbH, filled - (thumbH / 2.0)))

            ZStack(alignment: .bottom) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 3.5, height: trackLength)

                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: 3.5, height: max(3.5, thumbOffset + thumbH * 0.5))

                miniThumb(width: 9, height: thumbH, startPoint: .bottom, endPoint: .top)
                    .offset(y: -thumbOffset)
            }
            .frame(width: 11, height: trackLength, alignment: .bottom)
        }
    }

    private func miniThumb(width: CGFloat, height: CGFloat, startPoint: UnitPoint, endPoint: UnitPoint) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(red: 0.11, green: 0.11, blue: 0.12).opacity(0.95))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.36), Color.white.opacity(0.24)],
                            startPoint: startPoint,
                            endPoint: endPoint
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.68), lineWidth: 0.6)
            )
            .frame(width: width, height: height)
    }
}

private struct CatalogGalleryCardShell<Content: View>: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let onInspect: () -> Void
    let onQuickAdd: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var isHovered: Bool = false

    private var surfaceFill: Color {
        isHovered
            ? Color(red: 0.149, green: 0.149, blue: 0.165) // #26262A
            : Color(red: 0.114, green: 0.114, blue: 0.125) // #1D1D20
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            onInspect()
        } label: {
            ZStack(alignment: .topTrailing) {
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                statusBadge
                    .padding(7)
            }
            .frame(height: 74)
            .frame(maxWidth: .infinity)
            .background(
                shape
                    .fill(surfaceFill)
                    .overlay(
                        shape
                            .strokeBorder(Color.white.opacity(isHovered ? 0.16 : 0.08), lineWidth: 0.5)
                    )
            )
            .contentShape(shape)
        }
        .buttonStyle(CatalogCardPressStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            isHovered = false
        }
        .contextMenu {
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onQuickAdd()
            } label: {
                Label("Hızlı Ekle (\(kind.defaultSize.displayLabel))", systemImage: "plus.circle")
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if isHovered {
            Image(systemName: "chevron.right")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(.white.opacity(0.88))
                .frame(width: 18, height: 18)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                )
                .transition(.scale(scale: 0.8).combined(with: .opacity))
        } else {
            CatalogPlacedBadge(placedCount: placedCount)
        }
    }
}

// MARK: - Rich Visual Widget Preview Card

private struct CatalogRichWidgetCard: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let useBlackIconBackgrounds: Bool
    let onInspect: () -> Void
    let onQuickAdd: () -> Void

    var body: some View {
        CatalogGalleryCardShell(
            kind: kind,
            placedCount: placedCount,
            onInspect: onInspect,
            onQuickAdd: onQuickAdd
        ) {
            VStack(spacing: 6) {
                Spacer(minLength: 2)

                miniPreview
                    .frame(height: 32)

                Text(kind.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var miniPreview: some View {
        switch kind {
        case .mediaPlayer:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
                    .frame(width: 28, height: 28)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.76))
                        .frame(width: 46, height: 3.5)

                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.30))
                        .frame(width: 30, height: 2.5)

                    HStack(spacing: 7) {
                        Image(systemName: "backward.fill")
                        Image(systemName: "play.fill")
                        Image(systemName: "forward.fill")
                    }
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.84))
                }
            }

        case .connectivityCluster:
            HStack(spacing: 7) {
                MiniConnectivityOrb(symbol: "wifi", color: Color(red: 0.00, green: 0.48, blue: 1.00), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
                MiniConnectivityOrb(symbol: "personalhotspot", color: Color(red: 0.20, green: 0.78, blue: 0.35), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
                MiniConnectivityOrb(symbol: "dot.radiowaves.left.and.right", color: Color(red: 0.00, green: 0.48, blue: 1.00), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
                MiniConnectivityOrb(symbol: "moon.fill", color: Color(red: 0.35, green: 0.34, blue: 0.84), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
            }

        case .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider:
            HStack(spacing: 7) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(kind.accentColor)
                    .frame(width: 16, alignment: .center)

                MiniLiquidGlassScrubber(tint: kind.accentColor, axis: .horizontal, trackLength: 72)
            }

        case .batteryStatus:
            HStack(spacing: 7) {
                MiniBatteryRing(accentColor: kind.accentColor, diameter: 26, strokeWidth: 2.5, boltSize: 9.5)

                Text("%78")
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
            }

        default:
            Image(systemName: kind.systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

// MARK: - Clean 3-Column Quick Action Icon Tile

private struct CatalogActionIconTile: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let useBlackIconBackgrounds: Bool
    let onInspect: () -> Void
    let onQuickAdd: () -> Void

    var body: some View {
        CatalogGalleryCardShell(
            kind: kind,
            placedCount: placedCount,
            onInspect: onInspect,
            onQuickAdd: onQuickAdd
        ) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 34, height: 34)

                    Image(systemName: kind.systemImage)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(kind.title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
        }
    }
}

// MARK: - One-Click Visual Size Picker Stage

private struct CatalogSizePickerStage: View {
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
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                            hasCustomizedConnectivityItems = false
                            connectivityItems = defaultControls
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
                    HStack(spacing: 5) {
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

private struct CatalogConnectivityControlChip: View {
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
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isSelected ? 0.26 : 0.10), lineWidth: 0.5)
                        )
                        .frame(width: 16, height: 16)

                    Image(systemName: control.systemImage)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(control.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.72))
                    .lineLimit(1)

                if isSelected && !isDisabled {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                }
            }
            .padding(.leading, 5)
            .padding(.trailing, isSelected && !isDisabled ? 7 : 8)
            .frame(height: 25)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(isHovered ? 0.20 : 0.15)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.11 : 0.06)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(isSelected ? 0.30 : (isHovered && !isDisabled ? 0.16 : 0.09)),
                                lineWidth: 0.5
                            )
                    )
            )
            .opacity(isDisabled && !isSelected ? 0.38 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(helpText)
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

private struct CatalogShortcutChip: View {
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
                        .fill(isSelected ? accentColor : Color.white.opacity(0.10))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isSelected ? 0.28 : 0.10), lineWidth: 0.5)
                        )
                        .frame(width: 16, height: 16)

                    Image(systemName: isSelected ? "checkmark" : "play.fill")
                        .font(.system(size: isSelected ? 7.5 : 6.5, weight: .bold))
                        .foregroundColor(.white)
                }

                Text(name)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.72))
                    .lineLimit(1)

                if isSelected {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.55))
                }
            }
            .padding(.leading, 5)
            .padding(.trailing, isSelected ? 7 : 8)
            .frame(height: 25)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(isHovered ? 0.20 : 0.15)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.11 : 0.06)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(isSelected ? 0.30 : (isHovered && !isDisabled ? 0.16 : 0.09)),
                                lineWidth: 0.5
                            )
                    )
            )
            .opacity(isDisabled && !isSelected ? 0.38 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(helpText)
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

private struct CatalogCircleBackButton: View {
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(isHovered ? 1.0 : 0.90))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(Color.white.opacity(isHovered ? 0.16 : 0.09))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isHovered ? 0.20 : 0.10), lineWidth: 0.5)
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            if isHovered {
                isHovered = false
                LiquidGlassSliderCursor.setPointingHand(false)
            }
        }
        .help(helpText)
    }
}

private struct CatalogSizePillButton: View {
    let size: ControlGridSize
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            action()
        } label: {
            Text(size.displayLabel)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(isSelected ? .black : .white.opacity(0.80))
                .padding(.horizontal, 11)
                .frame(height: 25)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isSelected
                                ? Color.white
                                : Color.white.opacity(isHovered ? 0.14 : 0.08)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    Color.white.opacity(isSelected ? 0.40 : (isHovered ? 0.18 : 0.10)),
                                    lineWidth: 0.5
                                )
                        )
                )
        }
        .buttonStyle(CatalogCardPressStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            isHovered = false
        }
    }
}

// MARK: - Proportional Live Preview Tile

private struct CatalogProportionalPreviewTile: View {
    let kind: ControlModuleKind
    let gridSize: ControlGridSize
    let useBlackIconBackgrounds: Bool
    var connectivityItems: [ConnectivityControlKind]? = nil
    var pinnedShortcuts: [String]? = nil

    private var previewCellSize: CGFloat {
        kind == .connectivityCluster ? 44.0 : 52.0
    }

    private var previewSpacing: CGFloat {
        kind == .connectivityCluster ? 7.0 : 9.0
    }

    private var tileSize: CGSize {
        gridSize.pixelSize(cellSize: previewCellSize, spacing: previewSpacing)
    }

    private var tileShape: LiquidGlassTileShape {
        LiquidGlassTileShape(gridSize: gridSize, cellSize: previewCellSize)
    }

    private var usesVibrantRoundCircle: Bool {
        !kind.usesRichCatalogPreview && gridSize == .w1h1
    }

    private var backdropFill: Color {
        if usesVibrantRoundCircle {
            return useBlackIconBackgrounds ? .black : kind.accentColor
        }
        return Color(red: 0.142, green: 0.142, blue: 0.152) // #242427 Apple Dark Mode
    }

    var body: some View {
        ZStack {
            tileShape
                .fill(backdropFill)
                .overlay(
                    tileShape
                        .strokeBorder(
                            Color.white.opacity(usesVibrantRoundCircle ? 0.18 : 0.10),
                            lineWidth: 0.5
                        )
                )

            previewContent
                .padding(contentPadding)
                .frame(width: tileSize.width, height: tileSize.height)
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .clipShape(tileShape)
        .shadow(color: Color.black.opacity(0.32), radius: 8, x: 0, y: 4)
    }

    private var usesLiveCardPreviewPadding: Bool {
        switch kind {
        case .spaces, .keepAwake, .appearance, .downloads, .shortcuts, .calendar, .clipboard, .reminders, .sound:
            return true
        default:
            return false
        }
    }

    private var contentPadding: EdgeInsets {
        if usesLiveCardPreviewPadding {
            switch gridSize {
            case .w3h1, .w4h1:
                return EdgeInsets(top: 7, leading: 8, bottom: 7, trailing: 8)
            case .w2h2, .w3h2, .w4h2:
                return EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
            default:
                break
            }
        }
        switch gridSize {
        case .w1h1:
            return EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        case .w1h2:
            return EdgeInsets(top: 9, leading: 6, bottom: 9, trailing: 6)
        case .w2h1, .w3h1, .w4h1:
            return EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        case .w2h2, .w3h2, .w4h2:
            return EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12)
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        switch kind {
        case .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider:
            sliderPreview
        case .mediaPlayer:
            mediaPreview
        case .connectivityCluster:
            connectivityPreview
        case .batteryStatus:
            batteryPreview
        case .spaces:
            spacesPreview
        case .keepAwake:
            keepAwakePreview
        case .appearance:
            appearancePreview
        case .downloads:
            downloadsPreview
        case .shortcuts:
            shortcutsPreview
        case .calendar:
            calendarPreview
        case .clipboard:
            clipboardPreview
        case .reminders:
            remindersPreview
        case .sound:
            soundPreview
        default:
            quickActionPreview
        }
    }

    // MARK: Sliders Preview

    @ViewBuilder
    private var sliderPreview: some View {
        switch gridSize {
        case .w1h1:
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 2.2)
                    .frame(width: 40, height: 40)
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(kind.accentColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 40, height: 40)
                Image(systemName: kind.systemImage)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(.white)
            }

        case .w1h2:
            VStack(spacing: 5) {
                Text("%72")
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.68))

                MiniLiquidGlassScrubber(
                    tint: kind.accentColor,
                    axis: .vertical,
                    trackLength: 52,
                    fraction: 0.72
                )

                Image(systemName: kind.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(kind.accentColor)
            }

        case .w2h1, .w3h1, .w4h1:
            VStack(spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(kind.accentColor)

                    if gridSize != .w2h1 {
                        Text(kind.title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.90))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text("%72")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.65))
                }

                MiniLiquidGlassScrubber(
                    tint: kind.accentColor,
                    axis: .horizontal,
                    trackLength: max(68, tileSize.width - 28),
                    fraction: 0.72
                )
            }

        case .w2h2, .w3h2, .w4h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(kind.accentColor.opacity(0.18))
                            .frame(width: 26, height: 26)
                        Image(systemName: kind.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(kind.accentColor)
                    }

                    if gridSize != .w2h2 {
                        Text(kind.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text("%72")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.75))
                }

                Spacer(minLength: 4)

                if gridSize == .w2h2 {
                    Text(kind.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.bottom, 5)
                }

                MiniLiquidGlassScrubber(
                    tint: kind.accentColor,
                    axis: .horizontal,
                    trackLength: max(76, tileSize.width - 26),
                    fraction: 0.72
                )
            }
        }
    }

    // MARK: Media Preview

    @ViewBuilder
    private var mediaPreview: some View {
        switch gridSize {
        case .w2h1, .w3h1, .w4h1:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.84))
                        .frame(width: gridSize == .w2h1 ? 34 : (gridSize == .w3h1 ? 56 : 86), height: 4)
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.32))
                        .frame(width: gridSize == .w2h1 ? 22 : (gridSize == .w3h1 ? 38 : 54), height: 3)
                }

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    if gridSize == .w4h1 {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    Circle()
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(.black)
                                .offset(x: 0.5)
                        )
                    if gridSize == .w3h1 || gridSize == .w4h1 {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
            }

        case .w2h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                        )

                    Spacer()

                    HStack(spacing: 2) {
                        ForEach([7.0, 12.0, 9.0, 5.0], id: \.self) { h in
                            Capsule(style: .continuous)
                                .fill(kind.accentColor)
                                .frame(width: 2.2, height: h)
                        }
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.86))
                        .frame(width: 68, height: 4.5)
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.34))
                        .frame(width: 44, height: 3)
                }

                Spacer(minLength: 4)

                HStack {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                    Spacer()
                    Circle()
                        .fill(Color.white)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.black)
                                .offset(x: 0.5)
                        )
                    Spacer()
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                }
            }

        case .w3h2, .w4h2:
            let artDim: CGFloat = gridSize == .w4h2 ? 76 : 62
            HStack(spacing: 11) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .frame(width: artDim, height: artDim)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 0) {
                    Capsule(style: .continuous)
                        .fill(kind.accentColor.opacity(0.75))
                        .frame(width: 28, height: 3)

                    Spacer(minLength: 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.86))
                            .frame(width: gridSize == .w4h2 ? 96 : 66, height: 5)
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.34))
                            .frame(width: gridSize == .w4h2 ? 64 : 44, height: 3.5)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: gridSize == .w4h2 ? 12 : 7) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.78))
                        Circle()
                            .fill(Color.white)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Image(systemName: "play.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.black)
                                    .offset(x: 0.5)
                            )
                        Image(systemName: "forward.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.78))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        default:
            Image(systemName: kind.systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
        }
    }

    // MARK: Connectivity Preview

    @ViewBuilder
    private var connectivityPreview: some View {
        let resolved = ConnectivityControlKind.normalized(
            connectivityItems ?? ConnectivityControlKind.defaultItems(for: gridSize),
            for: gridSize
        )

        switch gridSize {
        case .w1h1:
            let first = resolved.first ?? .wifi
            MiniConnectivityOrb(
                symbol: first.systemImage,
                color: first.accentColor,
                diameter: 32,
                iconSize: 13.5,
                useBlackIconBackgrounds: useBlackIconBackgrounds
            )

        case .w2h1, .w3h1, .w4h1:
            HStack(spacing: resolved.count >= 4 ? 7 : 8) {
                ForEach(resolved) { control in
                    MiniConnectivityOrb(
                        symbol: control.systemImage,
                        color: control.accentColor,
                        diameter: 28,
                        iconSize: 11,
                        useBlackIconBackgrounds: useBlackIconBackgrounds
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let orbSize: CGFloat = gridSize == .w2h2 ? 32 : 34
            let hSpacing: CGFloat = gridSize == .w2h2 ? 7 : (gridSize == .w3h2 ? 9 : 10)
            let vSpacing: CGFloat = gridSize == .w2h2 ? 7 : 8
            if resolved.count <= 2 {
                HStack(spacing: hSpacing) {
                    ForEach(resolved) { control in
                        MiniConnectivityOrb(
                            symbol: control.systemImage,
                            color: control.accentColor,
                            diameter: orbSize,
                            iconSize: 13,
                            useBlackIconBackgrounds: useBlackIconBackgrounds
                        )
                    }
                }
            } else {
                let topCount = min(gridSize.colSpan, (resolved.count + 1) / 2)
                let topRow = Array(resolved.prefix(topCount))
                let bottomRow = Array(resolved.dropFirst(topCount))

                VStack(spacing: vSpacing) {
                    HStack(spacing: hSpacing) {
                        ForEach(topRow) { control in
                            MiniConnectivityOrb(
                                symbol: control.systemImage,
                                color: control.accentColor,
                                diameter: orbSize,
                                iconSize: 13,
                                useBlackIconBackgrounds: useBlackIconBackgrounds
                            )
                        }
                    }

                    if !bottomRow.isEmpty {
                        HStack(spacing: hSpacing) {
                            ForEach(bottomRow) { control in
                                MiniConnectivityOrb(
                                    symbol: control.systemImage,
                                    color: control.accentColor,
                                    diameter: orbSize,
                                    iconSize: 13,
                                    useBlackIconBackgrounds: useBlackIconBackgrounds
                                )
                            }
                        }
                    }
                }
            }

        default:
            EmptyView()
        }
    }

    // MARK: Battery Preview

    @ViewBuilder
    private var batteryPreview: some View {
        switch gridSize {
        case .w1h1:
            MiniBatteryRing(accentColor: kind.accentColor, diameter: 38, strokeWidth: 3.0, boltSize: 13)

        case .w2h1, .w3h1:
            HStack(spacing: 8) {
                MiniBatteryRing(accentColor: kind.accentColor, diameter: 30, strokeWidth: 2.6, boltSize: 10.5)

                VStack(alignment: .leading, spacing: 1) {
                    Text("%78")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    if gridSize == .w3h1 {
                        Text("Pil Durumu")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
            }

        case .w2h2, .w3h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    MiniBatteryRing(accentColor: kind.accentColor, diameter: 32, strokeWidth: 2.8, boltSize: 11.5)
                    Spacer()
                    Text("%78")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                }

                Spacer()

                Text(kind.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text("Güç & Şarj")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.52))
                    .lineLimit(1)
            }

        default:
            EmptyView()
        }
    }

    // MARK: Spaces Preview

    @ViewBuilder
    private var spacesPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            let isWide4 = (gridSize == .w4h1)
            HStack(spacing: isWide4 ? 7 : 5) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: isWide4 ? 13 : 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.74))
                    .frame(width: isWide4 ? 26 : 22, height: 36)

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 1, height: 16)

                HStack(spacing: isWide4 ? 5 : 4) {
                    ForEach(1...4, id: \.self) { index in
                        previewSpaceSegment(
                            index: index,
                            isCurrent: index == 1,
                            shape: Capsule(style: .continuous),
                            fontSize: isWide4 ? 12.5 : 11.5
                        )
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 36)
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompactWidth = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: isCompactWidth ? .center : .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Image(systemName: kind.systemImage)
                                .font(.system(size: isCompactWidth ? 9.5 : 10.5, weight: .semibold))
                                .foregroundColor(.white.opacity(0.78))

                            Text("Masaüstüler")
                                .font(.system(size: isCompactWidth ? 9.5 : 11, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        if !isCompactWidth {
                            Text("Masaüstü 1 · 4 Alan")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.45))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 3)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.36))
                        .padding(.top, isCompactWidth ? 0 : 1.5)
                }

                Spacer(minLength: isCompactWidth ? 6 : 8)

                if isCompactWidth {
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            previewSpaceSegment(
                                index: 1,
                                isCurrent: true,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                            previewSpaceSegment(
                                index: 2,
                                isCurrent: false,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                        }
                        HStack(spacing: 5) {
                            previewSpaceSegment(
                                index: 3,
                                isCurrent: false,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                            previewSpaceSegment(
                                index: 4,
                                isCurrent: false,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(spacing: gridSize == .w4h2 ? 6.5 : 5) {
                        ForEach(1...4, id: \.self) { index in
                            previewSpaceSegment(
                                index: index,
                                isCurrent: index == 1,
                                shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                fontSize: 13.0
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                }
            }

        default:
            quickActionPreview
        }
    }

    private func previewSpaceSegment<ShapeType: InsettableShape>(
        index: Int,
        isCurrent: Bool,
        shape: ShapeType,
        fontSize: CGFloat
    ) -> some View {
        previewPillButton(
            title: "\(index)",
            isActive: isCurrent,
            shape: shape,
            fontSize: fontSize
        )
    }

    private func previewPillButton<ShapeType: InsettableShape>(
        icon: String? = nil,
        title: String,
        isActive: Bool,
        shape: ShapeType,
        fontSize: CGFloat
    ) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: max(9, fontSize - 1.5), weight: isActive ? .bold : .semibold))
            }
            Text(title)
                .font(.system(size: fontSize, weight: isActive ? .bold : .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(isActive ? Color.black.opacity(0.88) : Color.white.opacity(0.76))
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            shape.fill(isActive ? Color(white: 0.96) : Color.white.opacity(0.08))
        )
        .overlay(
            Group {
                if !isActive {
                    shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
                }
            }
        )
    }

    private func previewHorizontalBar<Content: View>(
        icon: String,
        iconColor: Color? = nil,
        isActive: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isWide4 = (gridSize == .w4h1)
        return HStack(spacing: isWide4 ? 7 : 5) {
            Image(systemName: icon)
                .font(.system(size: isWide4 ? 13 : 12, weight: .semibold))
                .foregroundColor(isActive ? Color.black.opacity(0.88) : (iconColor ?? .white.opacity(0.76)))
                .frame(width: isWide4 ? 26 : 22, height: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? Color(white: 0.96) : Color.clear)
                )

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 1, height: 16)

            content()
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
    }

    private func previewCardHeader(
        icon: String,
        iconColor: Color? = nil,
        title: String,
        subtitle: String?,
        isCompactWidth: Bool,
        trailingIcon: String = "chevron.right"
    ) -> some View {
        HStack(alignment: isCompactWidth ? .center : .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: isCompactWidth ? 9.5 : 10.5, weight: .semibold))
                        .foregroundColor(iconColor ?? .white.opacity(0.78))

                    Text(title)
                        .font(.system(size: isCompactWidth ? 9.5 : 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                if let subtitle, !isCompactWidth {
                    Text(subtitle)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 3)

            Image(systemName: trailingIcon)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.36))
                .padding(.top, isCompactWidth ? 0 : 1.5)
        }
    }

    // MARK: Keep Awake Preview

    @ViewBuilder
    private var keepAwakePreview: some View {
        let options = ["30d", "1s", "2s", "∞"]
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage, isActive: true) {
                HStack(spacing: gridSize == .w4h1 ? 5 : 4) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                        previewPillButton(
                            title: label,
                            isActive: idx == 1,
                            shape: Capsule(style: .continuous),
                            fontSize: 11
                        )
                    }
                }
            }

        case .w2h2, .w3h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "Uyanık Tut",
                    subtitle: "1 sa kaldı",
                    isCompactWidth: isCompact,
                    trailingIcon: "circle.fill"
                )
                Spacer(minLength: isCompact ? 6 : 8)
                if isCompact {
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            previewPillButton(title: "30d", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                            previewPillButton(title: "1s", isActive: true, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                        }
                        HStack(spacing: 5) {
                            previewPillButton(title: "2s", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                            previewPillButton(title: "∞", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(spacing: 5) {
                        ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                            previewPillButton(title: label, isActive: idx == 1, shape: RoundedRectangle(cornerRadius: 10, style: .continuous), fontSize: 12)
                        }
                    }
                    .frame(height: 40)
                }
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Appearance Preview

    @ViewBuilder
    private var appearancePreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            HStack(spacing: 6) {
                previewPillButton(
                    icon: "moon.fill",
                    title: "Koyu Mod",
                    isActive: true,
                    shape: Capsule(style: .continuous),
                    fontSize: 10.5
                )
                previewPillButton(
                    icon: "sun.horizon.fill",
                    title: "Night Shift",
                    isActive: false,
                    shape: Capsule(style: .continuous),
                    fontSize: 10.5
                )
            }
            .frame(height: 36)

        case .w2h2, .w3h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "Görünüm",
                    subtitle: "Koyu Mod Açık",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: isCompact ? 6 : 8)
                HStack(spacing: 5) {
                    previewPillButton(
                        icon: "moon.fill",
                        title: isCompact ? "Koyu" : "Koyu Mod",
                        isActive: true,
                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                        fontSize: isCompact ? 9.5 : 10.5
                    )
                    previewPillButton(
                        icon: "sun.horizon.fill",
                        title: isCompact ? "Shift" : "Night Shift",
                        isActive: false,
                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                        fontSize: isCompact ? 9.5 : 10.5
                    )
                }
                .frame(height: isCompact ? nil : 40)
                .frame(maxHeight: isCompact ? .infinity : 40)
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Downloads Preview

    @ViewBuilder
    private var downloadsPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage, isActive: true) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Xcode_16.xip")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text("%68")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.74))
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color(white: 0.96)).frame(width: gridSize == .w4h1 ? 105 : 68)
                    }
                    .frame(height: 3)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "İndirmeler",
                    subtitle: "1 aktif indirme",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: 6)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Arşiv.zip")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text("%68")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.78))
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color(white: 0.96)).frame(width: isCompact ? 56 : 92)
                    }
                    .frame(height: 3)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Shortcuts Preview

    @ViewBuilder
    private var shortcutsPreview: some View {
        let customNames = (pinnedShortcuts ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let fallbackNames = ["Çalışma", "Temizle", "Yedekle", "Odak", "Plan", "Not"]
        let names = Array((customNames.isEmpty ? fallbackNames : customNames).prefix(gridSize.shortcutMaxItems))

        switch gridSize {
        case .w2h1 where !customNames.isEmpty:
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 32, height: 32)
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(kind.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(names[0])
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                HStack(spacing: 4) {
                    ForEach(Array(names.enumerated()), id: \.offset) { idx, label in
                        previewPillButton(
                            icon: "play.fill",
                            title: label,
                            isActive: idx == 0,
                            shape: Capsule(style: .continuous),
                            fontSize: 10
                        )
                    }
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let cols = isCompact ? 2 : 3
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "Kestirmeler",
                    subtitle: customNames.isEmpty ? "\(names.count) Kestirme" : "Özel · \(names.count) Kestirme",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: 6)

                if names.count <= cols {
                    HStack(spacing: 5) {
                        ForEach(Array(names.enumerated()), id: \.offset) { idx, label in
                            previewPillButton(
                                icon: "play.fill",
                                title: label,
                                isActive: idx == 0,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 9.5
                            )
                        }
                    }
                    .frame(height: 32)
                } else {
                    let topCount = Int(ceil(Double(names.count) / 2.0))
                    let top = Array(names.prefix(topCount))
                    let bottom = Array(names.dropFirst(topCount))
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            ForEach(Array(top.enumerated()), id: \.offset) { idx, label in
                                previewPillButton(
                                    icon: "play.fill",
                                    title: label,
                                    isActive: idx == 0,
                                    shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                    fontSize: 9.5
                                )
                            }
                        }
                        HStack(spacing: 5) {
                            ForEach(Array(bottom.enumerated()), id: \.offset) { _, label in
                                previewPillButton(
                                    icon: "play.fill",
                                    title: label,
                                    isActive: false,
                                    shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                    fontSize: 9.5
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Calendar, Clipboard, Reminders & Sound Previews

    @ViewBuilder
    private var calendarPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage, iconColor: kind.accentColor) {
                HStack(spacing: 5) {
                    HStack(spacing: 5) {
                        Capsule().fill(Color.blue).frame(width: 2.5, height: 18)
                        Text("Tasarım Toplantısı")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))

                    previewPillButton(title: "Katıl", isActive: true, shape: Capsule(style: .continuous), fontSize: 10)
                        .frame(width: 46)
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    iconColor: kind.accentColor,
                    title: "Takvim",
                    subtitle: "2 planlı",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    HStack(spacing: 6) {
                        Capsule().fill(Color.blue).frame(width: 2.5, height: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Ekip Toplantısı")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("14:00")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))

                    if !isCompact {
                        previewPillButton(title: "Katıl", isActive: true, shape: RoundedRectangle(cornerRadius: 10, style: .continuous), fontSize: 10.5)
                            .frame(width: 46, height: 40)
                    }
                }
            }

        default:
            quickActionPreview
        }
    }

    @ViewBuilder
    private var clipboardPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                previewPillButton(icon: "doc.text.fill", title: "https://apple.com", isActive: false, shape: Capsule(style: .continuous), fontSize: 10.5)
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(icon: kind.systemImage, title: "Pano", subtitle: "4 öğe", isCompactWidth: isCompact)
                Spacer(minLength: 6)
                VStack(spacing: 5) {
                    previewPillButton(icon: "doc.text.fill", title: "Not taslağı...", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                    previewPillButton(icon: "link", title: "apple.com/tr", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            quickActionPreview
        }
    }

    @ViewBuilder
    private var remindersPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                HStack(spacing: 6) {
                    Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 1.2).frame(width: 12, height: 12)
                    Text("Sunumu gözden geçir")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(icon: kind.systemImage, title: "Anımsatıcılar", subtitle: "2 bekliyor", isCompactWidth: isCompact, trailingIcon: "plus")
                Spacer(minLength: 6)
                VStack(spacing: 5) {
                    previewPillButton(icon: "circle", title: "Sunum", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                    previewPillButton(icon: "circle", title: "E-posta", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            quickActionPreview
        }
    }

    @ViewBuilder
    private var soundPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                HStack(spacing: 5) {
                    previewPillButton(icon: "airpodspro", title: "AirPods Pro", isActive: true, shape: Capsule(style: .continuous), fontSize: 10)
                    previewPillButton(icon: "laptopcomputer", title: "Hoparlör", isActive: false, shape: Capsule(style: .continuous), fontSize: 10)
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(icon: kind.systemImage, title: "AirPods Pro", subtitle: "S:%85 · Sğ:%85", isCompactWidth: isCompact)
                Spacer(minLength: 6)
                VStack(spacing: 5) {
                    previewPillButton(icon: "airpodspro", title: "AirPods Pro", isActive: true, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                    previewPillButton(icon: "laptopcomputer", title: "MacBook Pro", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Quick Actions Preview

    @ViewBuilder
    private var quickActionPreview: some View {
        switch gridSize {
        case .w1h1:
            Image(systemName: kind.systemImage)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(.white)

        case .w2h1, .w3h1, .w4h1:
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 32, height: 32)
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(kind.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    if gridSize == .w3h1 || gridSize == .w4h1 {
                        Text(kind.subtitle)
                            .font(.system(size: 9, weight: .regular))
                            .foregroundColor(.white.opacity(0.50))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }

        case .w2h2, .w3h2, .w4h2:
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 34, height: 34)
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                Spacer(minLength: 4)

                Text(kind.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(kind.subtitle)
                    .font(.system(size: 9.5, weight: .regular))
                    .foregroundColor(.white.opacity(0.50))
                    .lineLimit(gridSize == .w2h2 ? 1 : 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        default:
            EmptyView()
        }
    }
}
