// ClipboardObserver.swift
// DynamicNotch / Observers
//
// Apple-grade background clipboard monitor for DynamicNotch.
// Tracks NSPasteboard changeCount with minimal CPU footprint, parses rich content
// (Text, Images, Files, URLs), and provides seamless copy-back capabilities.

import AppKit
import Combine
import ImageIO
import UniformTypeIdentifiers

final class ClipboardObserver: ObservableObject {

    // MARK: - Models

    struct ClipboardItem: Identifiable, Equatable {
        let id: UUID
        let type: ItemType
        let displayName: String
        let detailText: String
        let preview: NSImage?
        let copiedDate: Date
        let rawContent: Any

        init(
            id: UUID = UUID(),
            type: ItemType,
            displayName: String,
            detailText: String,
            preview: NSImage? = nil,
            copiedDate: Date = Date(),
            rawContent: Any
        ) {
            self.id = id
            self.type = type
            self.displayName = displayName
            self.detailText = detailText
            self.preview = preview
            self.copiedDate = copiedDate
            self.rawContent = rawContent
        }

        static func == (lhs: ClipboardItem, rhs: ClipboardItem) -> Bool {
            lhs.id == rhs.id
        }

        enum ItemType: Equatable {
            case text(String)
            case image
            case file(URL)
            case files([URL])
            case url(URL)

            var systemIcon: String {
                switch self {
                case .text:
                    return "doc.text.fill"
                case .image:
                    return "photo.fill"
                case .files:
                    return "doc.on.doc.fill"
                case .file(let url):
                    let ext = url.pathExtension.lowercased()
                    switch ext {
                    case "png", "jpg", "jpeg", "heic", "webp", "gif", "svg":
                        return "photo.fill"
                    case "pdf":
                        return "doc.richtext.fill"
                    case "mp4", "mov", "mkv", "avi":
                        return "film.fill"
                    case "mp3", "m4a", "wav", "flac":
                        return "music.note"
                    case "zip", "tar", "gz", "rar", "7z":
                        return "archivebox.fill"
                    case "swift", "js", "ts", "py", "html", "css", "json", "sh":
                        return "chevron.left.forwardslash.chevron.right"
                    default:
                        return "doc.fill"
                    }
                case .url:
                    return "link"
                }
            }
        }
    }

    // MARK: - Published State

    @Published private(set) var clipboardItems: [ClipboardItem] = []
    @Published private(set) var lastCopiedItem: ClipboardItem? = nil

    // MARK: - Private Properties

    private struct PasteboardSnapshot {
        let discoveredFileURLs: [URL]
        let imageData: Data?
        let fallbackImage: NSImage?
        let webURL: URL?
        let stringValue: String?
    }

    private var pollingTimer: DispatchSourceTimer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lastChangeCount: Int = 0
    private var isInternalCopy: Bool = false
    private let maxItems: Int = 8
    private let processingQueue = DispatchQueue(label: "com.dynamicnotch.clipboard.processing", qos: .userInitiated)

    // MARK: - Initialization

    init() {
        if Thread.isMainThread {
            lastChangeCount = NSPasteboard.general.changeCount
        } else {
            DispatchQueue.main.sync {
                lastChangeCount = NSPasteboard.general.changeCount
            }
        }
        setupDisplaySleepObservers()
        startMonitoring()
    }

    deinit {
        stopMonitoring()
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    // MARK: - Monitoring Engine

    private func setupDisplaySleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let sleepObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.stopMonitoring()
        }
        let wakeObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.startMonitoring()
        }
        workspaceObservers.append(contentsOf: [sleepObs, wakeObs])
    }

    func startMonitoring() {
        pollingTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(500), repeating: .milliseconds(500), leeway: .milliseconds(150))
        timer.setEventHandler { [weak self] in
            self?.inspectPasteboard()
        }
        timer.resume()
        pollingTimer = timer
    }

    func stopMonitoring() {
        pollingTimer?.cancel()
        pollingTimer = nil
    }

    private func inspectPasteboard() {
        dispatchPrecondition(condition: .onQueue(.main))

        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount

        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        // If this change was initiated internally from DynamicNotch, skip adding a duplicate
        if isInternalCopy {
            isInternalCopy = false
            return
        }

        // Snapshot NSPasteboard exclusively on the Main Thread (AppKit's NSPasteboard is NOT thread-safe),
        // then perform file/image processing on a dedicated serial background queue.
        guard let snapshot = capturePasteboardSnapshot(pasteboard) else { return }

        processingQueue.async { [weak self] in
            self?.processSnapshot(snapshot)
        }
    }

    private func capturePasteboardSnapshot(_ pasteboard: NSPasteboard) -> PasteboardSnapshot? {
        dispatchPrecondition(condition: .onQueue(.main))

        guard let types = pasteboard.types, !types.isEmpty else { return nil }

        // 1. Files / Folders & URL objects
        var discoveredURLs: [URL] = []
        var firstWebURL: URL? = nil
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for url in urls {
                if url.isFileURL {
                    discoveredURLs.append(url)
                } else if firstWebURL == nil,
                          let scheme = url.scheme?.lowercased(),
                          (scheme == "http" || scheme == "https") {
                    firstWebURL = url
                }
            }
        }
        if discoveredURLs.isEmpty,
           let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            discoveredURLs.append(contentsOf: paths.map { URL(fileURLWithPath: $0) })
        }

        if !discoveredURLs.isEmpty {
            return PasteboardSnapshot(
                discoveredFileURLs: discoveredURLs,
                imageData: nil,
                fallbackImage: nil,
                webURL: nil,
                stringValue: nil
            )
        }

        // 2. Images (prefer immutable raw bytes so decoding happens off main thread)
        var imageData: Data? = nil
        var fallbackImage: NSImage? = nil
        if types.contains(.png), let data = pasteboard.data(forType: .png), !data.isEmpty {
            imageData = data
        } else if types.contains(.tiff), let data = pasteboard.data(forType: .tiff), !data.isEmpty {
            imageData = data
        } else if pasteboard.canReadObject(forClasses: [NSImage.self], options: nil) {
            fallbackImage = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage
        }

        if imageData != nil || fallbackImage != nil {
            return PasteboardSnapshot(
                discoveredFileURLs: [],
                imageData: imageData,
                fallbackImage: fallbackImage,
                webURL: firstWebURL,
                stringValue: nil
            )
        }

        // 3. Web URLs or Plain Text
        let stringValue = firstWebURL == nil ? pasteboard.string(forType: .string) : nil
        return PasteboardSnapshot(
            discoveredFileURLs: [],
            imageData: nil,
            fallbackImage: nil,
            webURL: firstWebURL,
            stringValue: stringValue
        )
    }

    private static func isSameContent(_ a: ClipboardItem, _ b: ClipboardItem) -> Bool {
        switch (a.type, b.type) {
        case (.text(let x), .text(let y)): return x == y
        case (.url(let x), .url(let y)):   return x == y
        case (.file(let x), .file(let y)): return x == y
        case (.files(let x), .files(let y)): return x == y
        default: return false
        }
    }

    private static func makePreviewThumbnail(
        url: URL? = nil,
        data: Data? = nil,
        fallbackImage: NSImage? = nil,
        maxPixelSize: Int = 720
    ) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]

        let source: CGImageSource?
        if let url {
            source = CGImageSourceCreateWithURL(url as CFURL, nil)
        } else if let data {
            source = CGImageSourceCreateWithData(data as CFData, nil)
        } else {
            source = nil
        }

        if let source, let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return NSImage(cgImage: cgImage, size: NSSize(width: CGFloat(cgImage.width) / 2.0, height: CGFloat(cgImage.height) / 2.0))
        }

        guard let fallbackImage else { return nil }
        let origSize = fallbackImage.size
        guard origSize.width > 0, origSize.height > 0 else { return fallbackImage }
        let maxPt = CGFloat(maxPixelSize) / 2.0
        let scale = min(maxPt / origSize.width, maxPt / origSize.height, 1.0)
        if scale >= 0.99 {
            return fallbackImage
        }
        let targetSize = NSSize(width: max(1, origSize.width * scale), height: max(1, origSize.height * scale))
        let downsampled = NSImage(size: targetSize)
        downsampled.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        fallbackImage.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: origSize),
            operation: .copy,
            fraction: 1.0
        )
        downsampled.unlockFocus()
        return downsampled
    }

    private func processSnapshot(_ snapshot: PasteboardSnapshot) {
        var createdItem: ClipboardItem? = nil

        // 1. Files / Folders (Finder copies - supports single and multi-file selections)
        var uniqueURLs: [URL] = []
        var seenPaths = Set<String>()
        for url in snapshot.discoveredFileURLs {
            if seenPaths.insert(url.path).inserted {
                uniqueURLs.append(url)
            }
        }

        if !uniqueURLs.isEmpty {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true

            if uniqueURLs.count == 1, let firstURL = uniqueURLs.first {
                let filename = firstURL.lastPathComponent
                let isDir = (try? firstURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                let icon = NSWorkspace.shared.icon(forFile: firstURL.path)
                icon.size = NSSize(width: 128, height: 128)

                var detail = isDir ? (isTurkish ? "Klasör" : "Folder") : firstURL.pathExtension.uppercased()
                if detail.isEmpty { detail = isTurkish ? "Dosya" : "File" }

                var thumbnail: NSImage? = nil
                let imageExtensions = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff"]
                if imageExtensions.contains(firstURL.pathExtension.lowercased()) {
                    thumbnail = Self.makePreviewThumbnail(url: firstURL)
                }

                createdItem = ClipboardItem(
                    type: .file(firstURL),
                    displayName: filename,
                    detailText: detail,
                    preview: thumbnail ?? icon,
                    rawContent: firstURL
                )
            } else {
                let count = uniqueURLs.count
                let firstURL = uniqueURLs[0]
                let firstFilename = firstURL.lastPathComponent
                let otherCount = count - 1

                let displayName: String
                if isTurkish {
                    displayName = "\(firstFilename) ve \(otherCount) dosya daha"
                } else {
                    displayName = "\(firstFilename) and \(otherCount) more file\(otherCount > 1 ? "s" : "")"
                }

                var totalBytes: Int64 = 0
                var hasValidSize = false
                for url in uniqueURLs {
                    if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
                       let size = values.fileSize {
                        totalBytes += Int64(size)
                        hasValidSize = true
                    }
                }

                let detailText: String
                if hasValidSize && totalBytes > 0 {
                    let sizeStr = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
                    detailText = isTurkish ? "\(count) Dosya • \(sizeStr)" : "\(count) Files • \(sizeStr)"
                } else {
                    detailText = isTurkish ? "\(count) Dosya" : "\(count) Files"
                }

                let icon = NSWorkspace.shared.icon(forFile: firstURL.path)
                icon.size = NSSize(width: 128, height: 128)
                var thumbnail: NSImage? = nil
                let imageExtensions = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff"]
                if imageExtensions.contains(firstURL.pathExtension.lowercased()) {
                    thumbnail = Self.makePreviewThumbnail(url: firstURL)
                }

                createdItem = ClipboardItem(
                    type: .files(uniqueURLs),
                    displayName: displayName,
                    detailText: detailText,
                    preview: thumbnail ?? icon,
                    rawContent: uniqueURLs
                )
            }
        }
        // 2. Images (Screenshots, copied bitmaps, photos)
        else if let image = snapshot.imageData.flatMap({ NSImage(data: $0) }) ?? snapshot.fallbackImage {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let size = image.size
            let detail = "\(Int(size.width)) × \(Int(size.height))"
            let previewThumb = Self.makePreviewThumbnail(data: snapshot.imageData, fallbackImage: image) ?? image

            createdItem = ClipboardItem(
                type: .image,
                displayName: isTurkish ? "Görüntü" : "Image",
                detailText: detail,
                preview: previewThumb,
                rawContent: image
            )
        }
        // 3. Web URLs (either as NSURL object or plain text string)
        else if let firstURL = snapshot.webURL {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let host = firstURL.host ?? (isTurkish ? "Web Bağlantısı" : "Web Link")
            createdItem = ClipboardItem(
                type: .url(firstURL),
                displayName: host,
                detailText: firstURL.absoluteString,
                preview: nil,
                rawContent: firstURL
            )
        }
        else if let urlString = snapshot.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                let validURL = URL(string: urlString),
                let scheme = validURL.scheme?.lowercased(),
                (scheme == "http" || scheme == "https") {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let host = validURL.host ?? (isTurkish ? "Web Bağlantısı" : "Web Link")
            createdItem = ClipboardItem(
                type: .url(validURL),
                displayName: host,
                detailText: urlString,
                preview: nil,
                rawContent: validURL
            )
        }
        // 4. Plain / Formatted Text
        else if let text = snapshot.stringValue, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let charCount = clean.count
            let lineCount = clean.components(separatedBy: .newlines).count
            let detail: String
            if isTurkish {
                detail = lineCount > 1 ? "\(lineCount) satır • \(charCount) harf" : "\(charCount) karakter"
            } else {
                detail = lineCount > 1 ? "\(lineCount) lines • \(charCount) chars" : "\(charCount) chars"
            }

            let lines = clean.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let firstLine = lines.first ?? clean
            let previewText = firstLine.count > 55 ? String(firstLine.prefix(55)) + "…" : firstLine

            createdItem = ClipboardItem(
                type: .text(clean),
                displayName: previewText,
                detailText: detail,
                preview: nil,
                rawContent: clean
            )
        }

        guard let newItem = createdItem else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            // Re-copying content that is already in the history: only bring it to the top,
            // without announcing it as a new copy (no `lastCopiedItem` change -> no animation).
            // Images are excluded because identical name/size does not guarantee identical pixels.
            if let existingIndex = self.clipboardItems.firstIndex(where: { Self.isSameContent($0, newItem) }) {
                let existing = self.clipboardItems.remove(at: existingIndex)
                self.clipboardItems.insert(existing, at: 0)
                return
            }

            // Remove duplicate if identical content already exists
            self.clipboardItems.removeAll { existing in
                existing.displayName == newItem.displayName && existing.detailText == newItem.detailText
            }

            self.clipboardItems.insert(newItem, at: 0)
            if self.clipboardItems.count > self.maxItems {
                self.clipboardItems = Array(self.clipboardItems.prefix(self.maxItems))
            }

            self.lastCopiedItem = newItem
        }
    }

    // MARK: - User Actions

    /// Restores the selected item back to macOS NSPasteboard with appropriate data flavor.
    func copyBackToClipboard(_ item: ClipboardItem) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.copyBackToClipboard(item)
            }
            return
        }

        let pasteboard = NSPasteboard.general
        isInternalCopy = true
        pasteboard.clearContents()

        switch item.type {
        case .text(let str):
            pasteboard.setString(str, forType: .string)
        case .image:
            if let image = item.rawContent as? NSImage {
                pasteboard.writeObjects([image])
                if let tiff = image.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff),
                   let pngData = rep.representation(using: .png, properties: [:]) {
                    pasteboard.setData(pngData, forType: .png)
                }
            }
        case .file(let url):
            pasteboard.writeObjects([url as NSURL])
            pasteboard.setPropertyList([url.path], forType: NSPasteboard.PasteboardType("NSFilenamesPboardType"))
        case .files(let urls):
            pasteboard.writeObjects(urls as [NSURL])
            let paths = urls.map(\.path)
            pasteboard.setPropertyList(paths, forType: NSPasteboard.PasteboardType("NSFilenamesPboardType"))
        case .url(let url):
            pasteboard.writeObjects([url as NSURL])
            pasteboard.setString(url.absoluteString, forType: .string)
        }

        lastChangeCount = pasteboard.changeCount
    }

    func removeItem(_ item: ClipboardItem) {
        clipboardItems.removeAll { $0.id == item.id }
        if lastCopiedItem?.id == item.id {
            lastCopiedItem = clipboardItems.first
        }
    }

    func clearAll() {
        clipboardItems.removeAll()
        lastCopiedItem = nil
    }
}
