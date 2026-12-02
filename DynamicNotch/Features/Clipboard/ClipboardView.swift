// ClipboardView.swift
// DynamicNotch / Features / Clipboard
//
// Apple-grade Frosted Dark Glass Clipboard History Viewer for DynamicNotch.
// Built to native macOS system standards:
// - Native SF Pro (system default) typography & SF Mono strictly for code snippets (100% App Store safe)
// - Concentric modular modal geometry (32pt outer notch corners -> 16pt inset -> 16pt hero & rail -> 12pt selector tiles)
// - Spotlight-style Focused Hero preview stage + concentric horizontal Quick-Selector rail
// - Zero overlay collision: dedicated HStack trailing delete action on strip tiles, live relative timestamps
// - Full non-destructive copy feedback and native NSItemProvider drag-and-drop

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ClipboardView: View {

    @ObservedObject var observer: ClipboardObserver
    let onDismiss: () -> Void
    var onItemsChanged: (([ClipboardObserver.ClipboardItem]) -> Void)? = nil

    init(
        observer: ClipboardObserver,
        onDismiss: @escaping () -> Void,
        onItemsChanged: (([ClipboardObserver.ClipboardItem]) -> Void)? = nil
    ) {
        self.observer = observer
        self.onDismiss = onDismiss
        self.onItemsChanged = onItemsChanged
    }

    @State private var selectedItemID: UUID? = nil
    @State private var isHoveringHero: Bool = false
    @State private var copiedItemID: UUID? = nil

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var items: [ClipboardObserver.ClipboardItem] {
        observer.clipboardItems
    }

    private var focusedItem: ClipboardObserver.ClipboardItem? {
        if let selectedItemID,
           let matched = items.first(where: { $0.id == selectedItemID }) {
            return matched
        }
        return items.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerBar

            if items.isEmpty {
                emptyHeroStage
            } else if let focused = focusedItem {
                focusedHeroStage(item: focused)

                if items.count >= 2 {
                    selectorRail
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if selectedItemID == nil || !items.contains(where: { $0.id == selectedItemID }) {
                selectedItemID = items.first?.id
            }
        }
        .onDisappear {
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
        }
        .onChange(of: items.first?.id) { _, newFirstID in
            if let newFirstID {
                selectedItemID = newFirstID
            }
        }
    }

    // MARK: - Apple Modal Header Bar (28pt)

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.11))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )

                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 11.0, weight: .semibold))
                    .foregroundColor(Color(red: 0.30, green: 0.66, blue: 1.0))
            }
            .frame(width: 24, height: 24)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(isTurkish ? "Pano Geçmişi" : "Clipboard History")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)

                if !items.isEmpty {
                    Text(isTurkish
                         ? "• \(items.count) öğe"
                         : "• \(items.count) \(items.count == 1 ? "item" : "items")")
                        .font(.system(size: 11.5, weight: .regular))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.46))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if !items.isEmpty {
                AppleTintedCapsuleButton(
                    title: isTurkish ? "Temizle" : "Clear",
                    systemImage: "trash",
                    role: .destructive,
                    size: .mini,
                    fillsWidth: false
                ) {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        observer.clearAll()
                        selectedItemID = nil
                        onDismiss()
                    }
                }
            }

            NotchCloseButton(tooltip: isTurkish ? "Kapat" : "Close") {
                onDismiss()
            }
        }
        .frame(height: 28)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Empty Stage

    private var emptyHeroStage: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 20, weight: .regular))
                .foregroundColor(.white.opacity(0.32))

            Text(isTurkish ? "Pano Geçmişi Boş" : "Clipboard is Empty")
                .font(.system(size: 13.0, weight: .semibold))
                .foregroundColor(.white.opacity(0.86))

            Text(isTurkish
                 ? "Kopyaladığınız metin, görsel, bağlantı veya dosyalar burada görünür."
                 : "Text, images, links, and files you copy appear here.")
                .font(.system(size: 11.5, weight: .regular))
                .foregroundColor(.white.opacity(0.46))
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .background(
            ZStack {
                LinearGradient(
                    colors: [
                        Color(white: 0.22).opacity(0.28),
                        Color(white: 0.08).opacity(0.16)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Rectangle()
                    .fill(.ultraThinMaterial)

                Color.white.opacity(0.02)
            }
            .environment(\.colorScheme, .dark)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.18),
                            Color.white.opacity(0.05)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
                )
        )
    }

    // MARK: - Spotlight Focused Hero Stage (Concentric 16pt Frosted Dark Glass)

    private func focusedHeroStage(item: ClipboardObserver.ClipboardItem) -> some View {
        let isSingle = items.count == 1
        let heroHeight: CGFloat = isSingle ? 120.0 : 104.0
        let isCopied = copiedItemID == item.id
        let isImage = Self.isImageItem(item)

        return Group {
            if isImage, let preview = item.preview {
                imageHeroBody(
                    item: item,
                    preview: preview,
                    heroHeight: heroHeight,
                    isCopied: isCopied
                )
            } else {
                switch item.type {
                case .file(let url):
                    singleFileHeroBody(
                        item: item,
                        url: url,
                        isCopied: isCopied
                    )
                case .files(let urls):
                    multiFileHeroBody(
                        item: item,
                        urls: urls,
                        isCopied: isCopied
                    )
                case .url(let url):
                    urlHeroBody(
                        item: item,
                        url: url,
                        isSingle: isSingle,
                        isCopied: isCopied
                    )
                case .text(let fullText):
                    textHeroBody(
                        item: item,
                        fullText: fullText,
                        isSingle: isSingle,
                        isCopied: isCopied
                    )
                case .image:
                    textHeroBody(
                        item: item,
                        fullText: item.displayName,
                        isSingle: isSingle,
                        isCopied: isCopied
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: heroHeight)
        .background(frostedHeroSurface(for: item, isImage: isImage))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(heroBorder(isCopied: isCopied))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHoveringHero = hovering
            }
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
        }
        .onTapGesture {
            handleItemTap(item)
        }
        .onDrag {
            ClipboardDragSupport.itemProvider(for: item)
        } preview: {
            ClipboardDragPreview(item: item)
        }
    }

    private func frostedHeroSurface(for item: ClipboardObserver.ClipboardItem, isImage: Bool) -> some View {
        ZStack {
            ClipboardHeroBackdropLayer(preview: isImage ? item.preview : nil)
                .equatable()

            Rectangle()
                .fill(.ultraThinMaterial)

            Color.white.opacity(isHoveringHero ? 0.055 : 0.02)
        }
        .environment(\.colorScheme, .dark)
    }

    private func heroBorder(isCopied: Bool) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(
                isCopied
                    ? AnyShapeStyle(
                        LinearGradient(
                            colors: [
                                Color(red: 0.20, green: 0.84, blue: 0.48).opacity(0.78),
                                Color(red: 0.20, green: 0.84, blue: 0.48).opacity(0.24)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    : AnyShapeStyle(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHoveringHero ? 0.26 : 0.18),
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    ),
                lineWidth: isCopied ? 1.0 : 0.6
            )
    }

    // MARK: - Hero Layout 1: Image Preview

    private func imageHeroBody(
        item: ClipboardObserver.ClipboardItem,
        preview: NSImage,
        heroHeight: CGFloat,
        isCopied: Bool
    ) -> some View {
        let thumbHeight = heroHeight - 16.0
        let thumbWidth: CGFloat = items.count == 1 ? 132.0 : 114.0

        let isRawClipboardImage: Bool
        let subtitlePrefix: String
        if case .file(let url) = item.type {
            isRawClipboardImage = false
            let folder = url.deletingLastPathComponent().lastPathComponent
            if !folder.isEmpty {
                subtitlePrefix = "\(item.detailText) • \(folder)"
            } else {
                subtitlePrefix = item.detailText
            }
        } else {
            isRawClipboardImage = true
            subtitlePrefix = item.detailText
        }

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.black.opacity(0.38))

                Image(nsImage: preview)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: thumbWidth, height: thumbHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .frame(width: thumbWidth, height: thumbHeight)
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            )

            VStack(alignment: .leading, spacing: 4) {
                if !isRawClipboardImage {
                    HStack(spacing: 5) {
                        Image(systemName: "photo.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))

                        Text(isTurkish ? "Görsel" : "Image")
                            .font(.system(size: 11.0, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                }

                Text(isRawClipboardImage ? (isTurkish ? "Pano Görseli" : "Copied Image") : item.displayName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(2)
                    .truncationMode(.middle)

                ClipboardRelativeTimeText(
                    prefix: subtitlePrefix,
                    copiedDate: item.copiedDate,
                    isTurkish: isTurkish
                )
                .font(.system(size: 11.0, weight: .regular))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.56))
                .lineLimit(1)
                .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            copyActionButton(isCopied: isCopied, compact: false) {
                handleItemTap(item)
            }
        }
        .padding(.leading, 8)
        .padding(.vertical, 8)
        .padding(.trailing, 12)
    }

    // MARK: - Hero Layout 2A: Single File

    private func singleFileHeroBody(
        item: ClipboardObserver.ClipboardItem,
        url: URL,
        isCopied: Bool
    ) -> some View {
        let folderName = url.deletingLastPathComponent().lastPathComponent
        let metadataPrefix = folderName.isEmpty
            ? item.detailText
            : "\(item.detailText) • \(folderName)"

        return HStack(spacing: 12) {
            Group {
                if let icon = item.preview {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 52, height: 52)
                        .shadow(color: .black.opacity(0.30), radius: 4, y: 2)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                            )
                        Image(systemName: item.type.systemIcon)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white.opacity(0.86))
                    }
                    .frame(width: 52, height: 52)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(2)
                    .truncationMode(.middle)

                ClipboardRelativeTimeText(
                    prefix: metadataPrefix,
                    copiedDate: item.copiedDate,
                    isTurkish: isTurkish
                )
                .font(.system(size: 11.0, weight: .regular))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.56))
                .lineLimit(1)
                .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            copyActionButton(isCopied: isCopied, compact: false) {
                handleItemTap(item)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Hero Layout 2B: Multi-File Selection

    private func multiFileHeroBody(
        item: ClipboardObserver.ClipboardItem,
        urls: [URL],
        isCopied: Bool
    ) -> some View {
        let previewNames = Self.multiFileNamesSummary(urls)

        return HStack(spacing: 12) {
            ClipboardMultiFileIconView(urls: urls, primaryIcon: item.preview)

            VStack(alignment: .leading, spacing: 3.5) {
                Text(item.displayName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)
                    .truncationMode(.middle)

                if !previewNames.isEmpty {
                    Text(previewNames)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.64))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                ClipboardRelativeTimeText(
                    prefix: item.detailText,
                    copiedDate: item.copiedDate,
                    isTurkish: isTurkish
                )
                .font(.system(size: 11.0, weight: .regular))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.48))
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            copyActionButton(isCopied: isCopied, compact: false) {
                handleItemTap(item)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Hero Layout 3: Web URL

    private func urlHeroBody(
        item: ClipboardObserver.ClipboardItem,
        url: URL,
        isSingle: Bool,
        isCopied: Bool
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(red: 0.22, green: 0.56, blue: 1.0).opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color(red: 0.35, green: 0.70, blue: 1.0).opacity(0.28), lineWidth: 0.5)
                    )

                Image(systemName: "safari.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(Color(red: 0.32, green: 0.68, blue: 1.0))
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)

                Text(url.absoluteString)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundColor(.white.opacity(0.60))
                    .lineLimit(isSingle ? 2 : 1)
                    .truncationMode(.middle)

                ClipboardRelativeTimeText(
                    prefix: isTurkish ? "Web Bağlantısı" : "Web Link",
                    copiedDate: item.copiedDate,
                    isTurkish: isTurkish
                )
                .font(.system(size: 11.0, weight: .regular))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.46))
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 11.0, weight: .semibold))
                        .foregroundColor(.white.opacity(0.86))
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.11))
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                                )
                        )
                }
                .buttonStyle(.plain)
                .help(isTurkish ? "Tarayıcıda Aç" : "Open in Browser")

                copyActionButton(isCopied: isCopied, compact: false) {
                    handleItemTap(item)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Hero Layout 4: Text / Code Quote

    private func textHeroBody(
        item: ClipboardObserver.ClipboardItem,
        fullText: String,
        isSingle: Bool,
        isCopied: Bool
    ) -> some View {
        let isCode = item.isLikelyCode
        let previewString = Self.cleanedPreviewText(fullText)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isCode ? "chevron.left.forwardslash.chevron.right" : "text.alignleft")
                    .font(.system(size: 11.0, weight: .semibold))
                    .foregroundColor(isCode ? Color(red: 0.35, green: 0.68, blue: 1.0) : .white.opacity(0.62))

                Text(isCode ? (isTurkish ? "Kod" : "Code") : (isTurkish ? "Metin" : "Text"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.80))

                ClipboardRelativeTimeText(
                    prefix: "• \(item.detailText)",
                    copiedDate: item.copiedDate,
                    isTurkish: isTurkish
                )
                .font(.system(size: 11.0, weight: .regular))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.48))
                .lineLimit(1)

                Spacer(minLength: 6)

                copyActionButton(isCopied: isCopied, compact: true) {
                    handleItemTap(item)
                }
            }

            Text(previewString)
                .font(isCode
                      ? .system(size: 11.5, weight: .regular, design: .monospaced)
                      : .system(size: 12.5, weight: .regular))
                .foregroundColor(.white.opacity(0.92))
                .lineSpacing(2.0)
                .lineLimit(isSingle ? 4 : 3)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Unified Copy Action CTA

    private func copyActionButton(isCopied: Bool, compact: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: compact ? 10.0 : 10.5, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))

                Text(isCopied
                     ? (isTurkish ? "Kopyalandı" : "Copied")
                     : (isTurkish ? "Kopyala" : "Copy"))
                    .font(.system(size: compact ? 11.0 : 11.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(isCopied ? .white : .white.opacity(0.92))
            .padding(.horizontal, compact ? 9 : 11)
            .frame(height: compact ? 24 : 28)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        isCopied
                            ? Color(red: 0.18, green: 0.78, blue: 0.44)
                            : Color.white.opacity(0.14)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isCopied
                                    ? Color(red: 0.34, green: 0.92, blue: 0.58).opacity(0.65)
                                    : Color.white.opacity(0.22),
                                lineWidth: 0.5
                            )
                    )
            )
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    // MARK: - Concentric Quick-Selector Rail (48pt Outer / 4pt Inset -> 12pt Tiles)

    private var selectorRail: some View {
        Group {
            if items.count <= 3 {
                HStack(spacing: 5) {
                    ForEach(items) { item in
                        ClipboardSelectorTile(
                            item: item,
                            isSelected: focusedItem?.id == item.id,
                            isCopiedFeedback: copiedItemID == item.id,
                            isTurkish: isTurkish,
                            onSelect: { selectItem(item) },
                            onDoubleTapCopy: {
                                selectItem(item)
                                handleItemTap(item)
                            },
                            onDelete: { removeItem(item) }
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(4)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 5) {
                            ForEach(items) { item in
                                ClipboardSelectorTile(
                                    item: item,
                                    isSelected: focusedItem?.id == item.id,
                                    isCopiedFeedback: copiedItemID == item.id,
                                    isTurkish: isTurkish,
                                    onSelect: { selectItem(item) },
                                    onDoubleTapCopy: {
                                        selectItem(item)
                                        handleItemTap(item)
                                    },
                                    onDelete: { removeItem(item) }
                                )
                                .id(item.id)
                                .frame(width: 132)
                            }
                        }
                        .padding(4)
                    }
                    .onChange(of: items.first?.id) { _, newFirstID in
                        guard let newFirstID else { return }
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(newFirstID, anchor: .leading)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(
            ZStack {
                Color(white: 0.10).opacity(0.55)
                Rectangle()
                    .fill(.ultraThinMaterial)
                Color.white.opacity(0.015)
            }
            .environment(\.colorScheme, .dark)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.12),
                            Color.white.opacity(0.04)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
                )
        )
        .onHover { hovering in
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
        }
    }

    // MARK: - Actions

    private func selectItem(_ item: ClipboardObserver.ClipboardItem) {
        guard selectedItemID != item.id else { return }
        selectedItemID = item.id
    }

    private func removeItem(_ item: ClipboardObserver.ClipboardItem) {
        let currentList = observer.clipboardItems
        var nextSelectedID = selectedItemID
        if focusedItem?.id == item.id,
           let idx = currentList.firstIndex(where: { $0.id == item.id }) {
            if idx + 1 < currentList.count {
                nextSelectedID = currentList[idx + 1].id
            } else if idx - 1 >= 0 {
                nextSelectedID = currentList[idx - 1].id
            } else {
                nextSelectedID = nil
            }
        }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            observer.removeItem(item)
            selectedItemID = nextSelectedID ?? observer.clipboardItems.first?.id
            if observer.clipboardItems.isEmpty {
                onDismiss()
            } else {
                onItemsChanged?(observer.clipboardItems)
            }
        }
    }

    private func handleItemTap(_ item: ClipboardObserver.ClipboardItem) {
        observer.copyBackToClipboard(item)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
            copiedItemID = item.id
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            withAnimation(.easeOut(duration: 0.20)) {
                if self.copiedItemID == item.id {
                    self.copiedItemID = nil
                }
            }
        }
    }

    // MARK: - Content Formatting Helpers

    static func isImageItem(_ item: ClipboardObserver.ClipboardItem) -> Bool {
        guard item.preview != nil else { return false }
        switch item.type {
        case .image:
            return true
        case .file(let url):
            let imageExts = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff"]
            return imageExts.contains(url.pathExtension.lowercased())
        default:
            return false
        }
    }

    static func relativeTimeText(for date: Date, now: Date, isTurkish: Bool) -> String {
        let elapsed = max(0, now.timeIntervalSince(date))
        if elapsed < 60 {
            return isTurkish ? "Şimdi" : "Now"
        } else if elapsed < 3600 {
            let mins = Int(elapsed / 60)
            return isTurkish ? "\(mins) dk" : "\(mins)m"
        } else if elapsed < 86400 {
            let hours = Int(elapsed / 3600)
            return isTurkish ? "\(hours) sa" : "\(hours)h"
        } else {
            let days = Int(elapsed / 86400)
            return isTurkish ? "\(days) g" : "\(days)d"
        }
    }

    private static func cleanedPreviewText(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > 260 ? String(trimmed.prefix(260)) + "…" : trimmed
    }

    static func isLikelyCode(_ text: String) -> Bool {
        ClipboardObserver.ClipboardItem.detectIsLikelyCode(text)
    }

    private static func multiFileNamesSummary(_ urls: [URL]) -> String {
        let names = urls.prefix(3).map(\.lastPathComponent)
        let joined = names.joined(separator: ", ")
        if urls.count > 3 {
            return "\(joined) +\(urls.count - 3)"
        }
        return joined
    }
}

private struct ClipboardRelativeTimeText: View {
    let prefix: String?
    let copiedDate: Date
    let isTurkish: Bool
    @Environment(\.isNotchContentVisible) private var isNotchContentVisible

    var body: some View {
        if isNotchContentVisible {
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                timeText(for: timeline.date)
            }
        } else {
            timeText(for: Date())
        }
    }

    private func timeText(for now: Date) -> Text {
        let relTime = ClipboardView.relativeTimeText(for: copiedDate, now: now, isTurkish: isTurkish)
        if let prefix, !prefix.isEmpty {
            return Text("\(prefix) • \(relTime)")
        } else {
            return Text(relTime)
        }
    }
}

// MARK: - Concentric Selector Strip Tile (12pt Radius inside 16pt Rail)

private struct ClipboardSelectorTile: View {

    let item: ClipboardObserver.ClipboardItem
    let isSelected: Bool
    let isCopiedFeedback: Bool
    let isTurkish: Bool
    let onSelect: () -> Void
    let onDoubleTapCopy: () -> Void
    let onDelete: () -> Void

    @State private var isHovering: Bool = false
    @State private var isHoveringDelete: Bool = false
    @State private var lastTapDate: Date = .distantPast

    var body: some View {
        HStack(spacing: 7) {
            miniLeadingIcon

            VStack(alignment: .leading, spacing: 1) {
                Text(tileTitle)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.80))
                    .lineLimit(1)
                    .truncationMode(.tail)

                ClipboardRelativeTimeText(
                    prefix: tileSubtitlePrefix,
                    copiedDate: item.copiedDate,
                    isTurkish: isTurkish
                )
                .font(.system(size: 10.5, weight: .regular))
                .monospacedDigit()
                .foregroundColor(.white.opacity(isSelected ? 0.56 : 0.42))
                .lineLimit(1)
                .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isCopiedFeedback {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(red: 0.20, green: 0.84, blue: 0.48))
                    .transition(.scale(scale: 0.75).combined(with: .opacity))
            } else if isHovering {
                Button(action: onDelete) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(isHoveringDelete ? 0.24 : 0.12))
                            .frame(width: 18, height: 18)

                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(.white.opacity(isHoveringDelete ? 1.0 : 0.78))
                    }
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringDelete = $0 }
                .onDisappear { isHoveringDelete = false }
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
        .frame(maxWidth: .infinity)
        .background(tileBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(tileBorder)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovering = hovering
                if !hovering {
                    isHoveringDelete = false
                }
            }
        }
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .onTapGesture {
            guard !isHoveringDelete else { return }
            let now = Date()
            let doubleClickThreshold = min(NSEvent.doubleClickInterval, 0.34)
            let isDoubleClick = ((NSApp.currentEvent?.clickCount ?? 1) >= 2)
                || (isSelected && now.timeIntervalSince(lastTapDate) <= doubleClickThreshold)
            lastTapDate = now
            if isDoubleClick {
                onDoubleTapCopy()
            } else {
                onSelect()
            }
        }
        .onDrag {
            ClipboardDragSupport.itemProvider(for: item)
        } preview: {
            ClipboardDragPreview(item: item)
        }
    }

    @ViewBuilder
    private var tileBackground: some View {
        if isSelected {
            LinearGradient(
                colors: [
                    Color.white.opacity(isHovering ? 0.18 : 0.15),
                    Color.white.opacity(0.08)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            Color.white.opacity(isHovering ? 0.08 : 0.0)
        }
    }

    private var tileBorder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(
                isCopiedFeedback
                    ? Color(red: 0.20, green: 0.84, blue: 0.48).opacity(0.65)
                    : (isSelected
                        ? Color.white.opacity(0.24)
                        : Color.white.opacity(isHovering ? 0.11 : 0.0)),
                lineWidth: isCopiedFeedback ? 0.8 : 0.5
            )
    }

    @ViewBuilder
    private var miniLeadingIcon: some View {
        let isImage = ClipboardView.isImageItem(item)
        if isImage, let preview = item.preview {
            Image(nsImage: preview)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                )
        } else {
            switch item.type {
            case .file:
                if let icon = item.preview {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 24, height: 24)
                } else {
                    fallbackMiniIcon(symbol: item.type.systemIcon, tint: .white.opacity(0.84))
                }

            case .files(let urls):
                ZStack(alignment: .bottomTrailing) {
                    if let icon = item.preview {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 22, height: 22)
                    } else {
                        fallbackMiniIcon(symbol: "doc.on.doc.fill", tint: .white.opacity(0.84))
                    }

                    Text("\(urls.count)")
                        .font(.system(size: 8.0, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .padding(.horizontal, 3.5)
                        .frame(height: 11)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color(red: 0.22, green: 0.56, blue: 1.0))
                        )
                        .offset(x: 3, y: 2)
                }
                .frame(width: 24, height: 24)

            case .url:
                fallbackMiniIcon(symbol: "safari.fill", tint: Color(red: 0.32, green: 0.68, blue: 1.0))

            case .text:
                let isCode = item.isLikelyCode
                fallbackMiniIcon(
                    symbol: isCode ? "chevron.left.forwardslash.chevron.right" : "text.alignleft",
                    tint: isCode ? Color(red: 0.35, green: 0.68, blue: 1.0) : .white.opacity(0.78)
                )

            case .image:
                fallbackMiniIcon(symbol: "photo.fill", tint: .white.opacity(0.84))
            }
        }
    }

    private func fallbackMiniIcon(symbol: String, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                )

            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(tint)
        }
        .frame(width: 24, height: 24)
    }

    private var tileTitle: String {
        switch item.type {
        case .files(let urls):
            if let first = urls.first {
                return first.lastPathComponent
            }
            return item.displayName
        case .image:
            return isTurkish ? "Görsel" : "Image"
        default:
            return item.displayName
        }
    }

    private var tileSubtitlePrefix: String {
        switch item.type {
        case .files(let urls):
            return isTurkish ? "\(urls.count) Dosya" : "\(urls.count) Files"
        case .file:
            return item.detailText
        case .image:
            return item.detailText
        case .url:
            return isTurkish ? "Bağlantı" : "Link"
        case .text:
            return item.isLikelyCode
                ? (isTurkish ? "Kod" : "Code")
                : (isTurkish ? "Metin" : "Text")
        }
    }
}

// MARK: - Isolated Equatable Hero Backdrop (Avoids re-blurring on hover)

private struct ClipboardHeroBackdropLayer: View, Equatable {
    let preview: NSImage?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.preview === rhs.preview
    }

    var body: some View {
        if let preview {
            GeometryReader { geo in
                Image(nsImage: preview)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: 28)
                    .scaleEffect(1.18)
                    .opacity(0.22)
            }
            .clipped()
            .drawingGroup()
        } else {
            LinearGradient(
                colors: [
                    Color(white: 0.24).opacity(0.32),
                    Color(white: 0.10).opacity(0.16)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - Stacked Multi-File Icon Composition

private enum ClipboardFileIconCache {
    static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 48
        return cache
    }()
}

private struct ClipboardMultiFileIconView: View {

    let urls: [URL]
    let primaryIcon: NSImage?

    @State private var loadedSecondaryIcon: NSImage?

    private var secondaryURL: URL? {
        urls.count > 1 ? urls[1] : nil
    }

    private var resolvedSecondaryIcon: NSImage? {
        if let loadedSecondaryIcon { return loadedSecondaryIcon }
        guard let path = secondaryURL?.path else { return nil }
        return ClipboardFileIconCache.cache.object(forKey: path as NSString)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let sec = resolvedSecondaryIcon {
                Image(nsImage: sec)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 38, height: 38)
                    .opacity(0.74)
                    .rotationEffect(.degrees(7))
                    .offset(x: 5, y: -3)
            }

            if let pri = primaryIcon {
                Image(nsImage: pri)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 46, height: 46)
                    .shadow(color: .black.opacity(0.32), radius: 4, y: 2)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.11))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white.opacity(0.86))
                }
                .frame(width: 46, height: 46)
            }

            Text("\(urls.count)")
                .font(.system(size: 10.5, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .frame(height: 17)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(red: 0.22, green: 0.56, blue: 1.0))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.black.opacity(0.35), lineWidth: 0.8)
                        )
                )
                .offset(x: 4, y: 2)
        }
        .frame(width: 54, height: 50, alignment: .leading)
        .task(id: secondaryURL) {
            guard let url = secondaryURL else {
                loadedSecondaryIcon = nil
                return
            }
            let key = url.path as NSString
            if let cached = ClipboardFileIconCache.cache.object(forKey: key) {
                loadedSecondaryIcon = cached
                return
            }
            let loaded = await Task.detached(priority: .userInitiated) { () -> NSImage in
                let raw = NSWorkspace.shared.icon(forFile: url.path)
                let copy = (raw.copy() as? NSImage) ?? raw
                copy.size = NSSize(width: 96, height: 96)
                ClipboardFileIconCache.cache.setObject(copy, forKey: key)
                return copy
            }.value
            if !Task.isCancelled && secondaryURL?.path == url.path {
                loadedSecondaryIcon = loaded
            }
        }
    }
}

// MARK: - Universal Drag & Drop Support

private enum ClipboardDragSupport {

    private static let encodeQueue = DispatchQueue(label: "com.dynamicnotch.clipboard.dragencode", qos: .userInitiated)
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "gif", "webp"]

    static func itemProvider(for item: ClipboardObserver.ClipboardItem) -> NSItemProvider {
        switch item.type {
        case .file(let url):
            let provider = NSItemProvider(object: url as NSURL)
            provider.suggestedName = url.lastPathComponent

            let ext = url.pathExtension.lowercased()
            if imageExtensions.contains(ext) {
                provider.registerFileRepresentation(forTypeIdentifier: UTType.image.identifier, fileOptions: [], visibility: .all) { completion in
                    completion(url, false, nil)
                    return nil
                }
                let dataType = UTType(filenameExtension: ext) ?? .image
                provider.registerDataRepresentation(forTypeIdentifier: dataType.identifier, visibility: .all) { completion in
                    encodeQueue.async {
                        let data = try? Data(contentsOf: url)
                        completion(data, nil)
                    }
                    return nil
                }
            }
            return provider

        case .files(let urls):
            guard let firstURL = urls.first else { return NSItemProvider() }
            let provider = NSItemProvider(object: firstURL as NSURL)
            provider.suggestedName = firstURL.lastPathComponent

            let paths = urls.map(\.path)
            if let plistData = try? PropertyListSerialization.data(fromPropertyList: paths, format: .xml, options: 0) {
                provider.registerDataRepresentation(forTypeIdentifier: "NSFilenamesPboardType", visibility: .all) { completion in
                    completion(plistData, nil)
                    return nil
                }
            }

            let uriList = urls.map(\.absoluteString).joined(separator: "\r\n")
            if let uriData = uriList.data(using: .utf8) {
                provider.registerDataRepresentation(forTypeIdentifier: "text/uri-list", visibility: .all) { completion in
                    completion(uriData, nil)
                    return nil
                }
            }

            let pathsText = paths.joined(separator: "\n")
            if let textData = pathsText.data(using: .utf8) {
                provider.registerDataRepresentation(forTypeIdentifier: UTType.plainText.identifier, visibility: .all) { completion in
                    completion(textData, nil)
                    return nil
                }
            }

            return provider

        case .image:
            let itemID = item.id
            if let stored = item.rawContent as? ClipboardObserver.StoredClipboardImage {
                let provider = NSItemProvider()
                provider.suggestedName = "image.png"

                provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) { completion in
                    encodeQueue.async {
                        if let existingURL = stored.fileURL,
                           stored.utType == .png,
                           FileManager.default.fileExists(atPath: existingURL.path) {
                            completion(existingURL, false, nil)
                            return
                        }
                        let result = resolveStoredPNGDataAndTempURL(for: stored, id: itemID)
                        completion(result?.fileURL, false, nil)
                    }
                    return nil
                }

                provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
                    encodeQueue.async {
                        if stored.utType == .png, let raw = readStoredBytes(for: stored) {
                            completion(raw, nil)
                            return
                        }
                        let result = resolveStoredPNGDataAndTempURL(for: stored, id: itemID)
                        completion(result?.data, nil)
                    }
                    return nil
                }

                provider.registerDataRepresentation(forTypeIdentifier: UTType.tiff.identifier, visibility: .all) { completion in
                    encodeQueue.async {
                        if stored.utType == .tiff, let raw = readStoredBytes(for: stored) {
                            completion(raw, nil)
                            return
                        }
                        if let raw = readStoredBytes(for: stored), let image = NSImage(data: raw) {
                            completion(image.tiffRepresentation, nil)
                        } else {
                            completion(nil, nil)
                        }
                    }
                    return nil
                }

                return provider
            }

            guard let image = (item.rawContent as? NSImage) ?? item.preview else {
                return NSItemProvider()
            }
            let provider = NSItemProvider()
            provider.suggestedName = "image.png"

            provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier, fileOptions: [], visibility: .all) { completion in
                encodeQueue.async {
                    let result = resolvePNGDataAndTempURL(for: image, id: itemID)
                    completion(result?.fileURL, false, nil)
                }
                return nil
            }

            provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
                encodeQueue.async {
                    let result = resolvePNGDataAndTempURL(for: image, id: itemID)
                    completion(result?.data, nil)
                }
                return nil
            }

            provider.registerDataRepresentation(forTypeIdentifier: UTType.tiff.identifier, visibility: .all) { completion in
                encodeQueue.async {
                    completion(image.tiffRepresentation, nil)
                }
                return nil
            }

            return provider

        case .url(let url):
            let provider = NSItemProvider(object: url as NSURL)
            provider.suggestedName = item.displayName
            if let stringData = url.absoluteString.data(using: .utf8) {
                provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { completion in
                    completion(stringData, nil)
                    return nil
                }
                provider.registerDataRepresentation(forTypeIdentifier: UTType.plainText.identifier, visibility: .all) { completion in
                    completion(stringData, nil)
                    return nil
                }
            }
            return provider

        case .text(let text):
            let provider = NSItemProvider(object: text as NSString)
            if let textData = text.data(using: .utf8) {
                provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { completion in
                    completion(textData, nil)
                    return nil
                }
                provider.registerDataRepresentation(forTypeIdentifier: UTType.plainText.identifier, visibility: .all) { completion in
                    completion(textData, nil)
                    return nil
                }
                provider.registerDataRepresentation(forTypeIdentifier: UTType.text.identifier, visibility: .all) { completion in
                    completion(textData, nil)
                    return nil
                }
            }
            return provider
        }
    }

    private static func readStoredBytes(for stored: ClipboardObserver.StoredClipboardImage) -> Data? {
        if let fileURL = stored.fileURL, let diskData = try? Data(contentsOf: fileURL), !diskData.isEmpty {
            return diskData
        }
        return stored.inlineData
    }

    private static func resolveStoredPNGDataAndTempURL(
        for stored: ClipboardObserver.StoredClipboardImage,
        id: UUID
    ) -> (data: Data, fileURL: URL)? {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("DynamicNotchClipboard", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        let fileURL = tempDir.appendingPathComponent("image.png")

        if FileManager.default.fileExists(atPath: fileURL.path),
           let existingData = try? Data(contentsOf: fileURL) {
            return (existingData, fileURL)
        }

        guard let sourceBytes = readStoredBytes(for: stored) else { return nil }
        let pngData: Data? = (stored.utType == .png)
            ? sourceBytes
            : ClipboardObserver.encodePNGData(from: sourceBytes)
        guard let pngData else { return nil }

        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true, attributes: nil)
            try pngData.write(to: fileURL, options: .atomic)
            return (pngData, fileURL)
        } catch {
            return nil
        }
    }

    private static func resolvePNGDataAndTempURL(for image: NSImage, id: UUID) -> (data: Data, fileURL: URL)? {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("DynamicNotchClipboard", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true, attributes: nil)
            let fileURL = tempDir.appendingPathComponent("image.png")

            if FileManager.default.fileExists(atPath: fileURL.path),
               let existingData = try? Data(contentsOf: fileURL) {
                return (existingData, fileURL)
            }

            let pngData: Data?
            if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                pngData = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
            } else if let tiffData = image.tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: tiffData) {
                pngData = bitmap.representation(using: .png, properties: [:])
            } else {
                pngData = nil
            }

            guard let pngData else { return nil }
            try pngData.write(to: fileURL)
            return (pngData, fileURL)
        } catch {
            return nil
        }
    }
}

private struct ClipboardDragPreview: View {

    let item: ClipboardObserver.ClipboardItem

    var body: some View {
        let isImage = ClipboardView.isImageItem(item)

        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                if let preview = item.preview {
                    Image(nsImage: preview)
                        .resizable()
                        .aspectRatio(contentMode: isImage ? .fill : .fit)
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 28, height: 28)
                        .overlay(
                            Image(systemName: item.type.systemIcon)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.white.opacity(0.90))
                        )
                }

                if case .files(let urls) = item.type {
                    Text("\(urls.count)")
                        .font(.system(size: 8.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .frame(height: 12)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color(red: 0.22, green: 0.56, blue: 1.0))
                        )
                        .offset(x: 4, y: 3)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: 12.0, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(item.detailText)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(.white.opacity(0.58))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.88))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6)
                )
                .shadow(color: .black.opacity(0.38), radius: 8, x: 0, y: 4)
        )
    }
}
