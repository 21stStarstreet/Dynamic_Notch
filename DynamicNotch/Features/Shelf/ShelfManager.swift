// ShelfManager.swift
// DynamicNotch / Features / Shelf
//
// Central manager for items stored temporarily on the Notch Shelf (Tray).
// Generates QuickLook retina thumbnails, coordinates drag-and-drop ingestion,
// and provides Apple-grade haptic feedback.

import Foundation
import AppKit
import QuickLookThumbnailing
import SwiftUI

@MainActor
final class ShelfManager: ObservableObject {

    static let shared = ShelfManager()

    // MARK: - Published State

    @Published private(set) var items: [ShelfItem] = []
    @Published var isDragApproaching: Bool = false
    @Published var isDropZoneTargeted: Bool = false

    private let maxItems: Int = 20
    private let metadataQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.shelf.metadata", qos: .userInitiated)

    private init() {}

    // MARK: - Ingestion & Item Management

    /// Ingests a list of file URLs dropped into the shelf, resolving metadata and QuickLook thumbnails asynchronously.
    func add(urls: [URL]) {
        guard !urls.isEmpty else { return }

        var existingPaths = Set(items.map(\.url.path))
        var uniqueURLs: [URL] = []
        uniqueURLs.reserveCapacity(urls.count)
        for url in urls where existingPaths.insert(url.path).inserted {
            uniqueURLs.append(url)
        }
        guard !uniqueURLs.isEmpty else { return }

        // Trigger Apple tactile feedback on successful drop reception
        NSHapticFeedbackManager.defaultPerformer.perform(
            .alignment,
            performanceTime: .now
        )

        metadataQueue.async { [weak self] in
            let prepared: [ShelfItem] = uniqueURLs.map { url in
                let meta = Self.resolveFileMetadata(for: url)
                return ShelfItem(
                    url: url,
                    name: url.lastPathComponent,
                    fileSizeString: meta.sizeString,
                    isDirectory: meta.isDirectory,
                    thumbnail: nil
                )
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                let currentPaths = Set(self.items.map(\.url.path))
                let freshItems = prepared.filter { !currentPaths.contains($0.url.path) }
                guard !freshItems.isEmpty else { return }

                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    self.items.insert(contentsOf: freshItems.reversed(), at: 0)
                    if self.items.count > self.maxItems {
                        self.items = Array(self.items.prefix(self.maxItems))
                    }
                }

                let retainedIDs = Set(self.items.map(\.id))
                for item in freshItems where retainedIDs.contains(item.id) {
                    self.generateThumbnail(for: item.url, itemId: item.id)
                }
            }
        }
    }

    /// Removes an item from the shelf by UUID with animation.
    func remove(id: UUID) {
        NSHapticFeedbackManager.defaultPerformer.perform(
            .alignment,
            performanceTime: .now
        )
        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            items.removeAll(where: { $0.id == id })
        }
    }

    /// Clears all items currently in the shelf.
    func clearAll() {
        guard !items.isEmpty else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(
            .levelChange,
            performanceTime: .now
        )
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            items.removeAll()
        }
    }

    /// Reveals the selected file in macOS Finder.
    func revealInFinder(item: ShelfItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    /// Opens the file with its default macOS viewer application.
    func openFile(item: ShelfItem) {
        NSWorkspace.shared.open(item.url)
    }

    // MARK: - QuickLook Thumbnail Generation

    private func generateThumbnail(for url: URL, itemId: UUID) {
        let size = CGSize(width: 96, height: 96)
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: scale,
            representationTypes: .all
        )

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, error in
            guard let self = self, let cgImage = representation?.cgImage else { return }

            let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: 48, height: 48))

            DispatchQueue.main.async {
                if let index = self.items.firstIndex(where: { $0.id == itemId }) {
                    let old = self.items[index]
                    withAnimation(.easeOut(duration: 0.18)) {
                        self.items[index] = ShelfItem(
                            id: old.id,
                            url: old.url,
                            name: old.name,
                            fileSizeString: old.fileSizeString,
                            isDirectory: old.isDirectory,
                            thumbnail: nsImage,
                            creationDate: old.creationDate
                        )
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private nonisolated static func resolveFileMetadata(for url: URL) -> (sizeString: String, isDirectory: Bool) {
        do {
            let resourceValues = try url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
            if resourceValues.isDirectory == true {
                return ("KLASÖR", true)
            }
            if let size = resourceValues.fileSize {
                return (ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file), false)
            }
        } catch {}
        return ("", false)
    }
}
