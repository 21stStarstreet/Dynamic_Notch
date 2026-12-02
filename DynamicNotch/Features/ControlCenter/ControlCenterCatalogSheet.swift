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

    private var placedCountsByKind: [ControlModuleKind: Int] {
        var counts: [ControlModuleKind: Int] = [:]
        counts.reserveCapacity(manager.items.count)
        for item in manager.items {
            counts[item.kind, default: 0] += 1
        }
        return counts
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
                        placedCount: placedCountsByKind[activeKind, default: 0],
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
        let modules = matchingModules
        let countsByKind = placedCountsByKind

        return Group {
            if modules.isEmpty {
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
                        LazyVStack(alignment: .leading, spacing: 14) {
                            Color.clear
                                .frame(height: 0)
                                .id("galleryTop")

                            if !isSearching && selectedCategory == nil {
                                let grouped = Dictionary(grouping: modules, by: \.category)
                                ForEach(ControlCenterCategory.allCases) { category in
                                    if let categoryItems = grouped[category], !categoryItems.isEmpty {
                                        gallerySection(
                                            title: category.sidebarTitle,
                                            items: categoryItems,
                                            placedCounts: countsByKind
                                        )
                                    }
                                }
                            } else {
                                if isSearching {
                                    Text("Arama Sonuçları")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.46))
                                        .padding(.bottom, -6)
                                }
                                galleryItemsGrid(for: modules, placedCounts: countsByKind)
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
    private func gallerySection(
        title: String,
        items: [ControlModuleKind],
        placedCounts: [ControlModuleKind: Int]
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.46))
                .padding(.leading, 2)

            galleryItemsGrid(for: items, placedCounts: placedCounts)
        }
    }

    @ViewBuilder
    private func galleryItemsGrid(
        for items: [ControlModuleKind],
        placedCounts: [ControlModuleKind: Int]
    ) -> some View {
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
                            placedCount: placedCounts[kind, default: 0],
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
                            placedCount: placedCounts[kind, default: 0],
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
