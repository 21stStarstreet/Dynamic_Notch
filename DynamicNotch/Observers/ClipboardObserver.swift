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

// MARK: - Unified NSPasteboard Monitor Service

/// Coalesces AppKit `NSPasteboard` reads across all observers for a single `changeCount` tick
/// so multiple subscribers (e.g. `ClipboardObserver` + `ScreenshotObserver`) never copy
/// multi-megabyte image buffers or query URL objects twice for the same pasteboard update.
@MainActor
final class SharedPasteboardChange {
    let changeCount: Int
    let types: [NSPasteboard.PasteboardType]
    private let pasteboard: NSPasteboard

    private var didReadURLs = false
    private var cachedFileURLs: [URL] = []
    private var cachedWebURL: URL? = nil

    private var didReadImage = false
    private var cachedPNGData: Data? = nil
    private var cachedTIFFData: Data? = nil
    private var cachedFallbackImage: NSImage? = nil

    private var didReadString = false
    private var cachedString: String? = nil

    init(changeCount: Int, types: [NSPasteboard.PasteboardType], pasteboard: NSPasteboard) {
        self.changeCount = changeCount
        self.types = types
        self.pasteboard = pasteboard
    }

    func containsFileURLs() -> Bool {
        let hasExplicitFileType = types.contains(NSPasteboard.PasteboardType("public.file-url")) ||
                                  types.contains(.fileURL) ||
                                  types.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType"))
        if hasExplicitFileType {
            return true
        }
        let hasURLMetadata = types.contains(.URL) ||
                             types.contains(NSPasteboard.PasteboardType("public.url"))
        guard hasURLMetadata else { return false }
        return !readURLs().fileURLs.isEmpty
    }

    func readURLs() -> (fileURLs: [URL], firstWebURL: URL?) {
        if didReadURLs {
            return (cachedFileURLs, cachedWebURL)
        }
        didReadURLs = true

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

        cachedFileURLs = discoveredURLs
        cachedWebURL = firstWebURL
        return (discoveredURLs, firstWebURL)
    }

    func readImagePayload() -> (pngData: Data?, tiffData: Data?, fallbackImage: NSImage?) {
        if didReadImage {
            return (cachedPNGData, cachedTIFFData, cachedFallbackImage)
        }
        didReadImage = true

        if types.contains(.png), let data = pasteboard.data(forType: .png), !data.isEmpty {
            cachedPNGData = data
        } else if types.contains(.tiff), let data = pasteboard.data(forType: .tiff), !data.isEmpty {
            cachedTIFFData = data
        } else if pasteboard.canReadObject(forClasses: [NSImage.self], options: nil) {
            cachedFallbackImage = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage
        }

        return (cachedPNGData, cachedTIFFData, cachedFallbackImage)
    }

    func readString() -> String? {
        if didReadString {
            return cachedString
        }
        didReadString = true
        cachedString = pasteboard.string(forType: .string)
        return cachedString
    }
}

@MainActor
final class PasteboardMonitorService {
    static let shared = PasteboardMonitorService()

    private var pollingTimer: DispatchSourceTimer?
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var subscribers: [UUID: @MainActor (SharedPasteboardChange) -> Void] = [:]
    private var subscriberOrder: [UUID] = []
    private var ignoredChangeCounts: [UUID: Int] = [:]

    private init() {}

    func subscribe(id: UUID, handler: @escaping @MainActor (SharedPasteboardChange) -> Void) {
        let wasEmpty = subscribers.isEmpty
        if subscribers[id] == nil {
            subscriberOrder.append(id)
        }
        subscribers[id] = handler
        if wasEmpty {
            lastChangeCount = NSPasteboard.general.changeCount
            startTimerIfNeeded()
        }
    }

    func unsubscribe(id: UUID) {
        subscribers.removeValue(forKey: id)
        subscriberOrder.removeAll { $0 == id }
        ignoredChangeCounts.removeValue(forKey: id)
        if subscribers.isEmpty {
            pollingTimer?.cancel()
            pollingTimer = nil
        }
    }

    func ignoreChangeCount(_ changeCount: Int, for id: UUID) {
        ignoredChangeCounts[id] = changeCount
    }

    private func startTimerIfNeeded() {
        guard pollingTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(500), repeating: .milliseconds(500), leeway: .milliseconds(150))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.inspectPasteboard()
            }
        }
        timer.resume()
        pollingTimer = timer
    }

    private func inspectPasteboard() {
        guard !subscribers.isEmpty else { return }

        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        guard let types = pasteboard.types, !types.isEmpty else { return }
        let change = SharedPasteboardChange(changeCount: currentCount, types: types, pasteboard: pasteboard)

        for id in subscriberOrder {
            if let ignored = ignoredChangeCounts[id] {
                ignoredChangeCounts.removeValue(forKey: id)
                if ignored == currentCount {
                    continue
                }
            }
            subscribers[id]?(change)
        }
    }
}

final class ClipboardObserver: ObservableObject, ObserverLifecycleManaging {

    // MARK: - Models

    /// Low-RAM backing store for copied images: retains compressed bytes on disk in `$TMPDIR`
    /// (with an inline compressed fallback only if disk write fails), avoiding full-res decoded bitmaps in RAM.
    struct StoredClipboardImage {
        let fileURL: URL?
        let inlineData: Data?
        let utType: UTType
        let pixelWidth: Int
        let pixelHeight: Int
    }

    struct ClipboardItem: Identifiable, Equatable {
        let id: UUID
        let type: ItemType
        let displayName: String
        let detailText: String
        let preview: NSImage?
        let copiedDate: Date
        let rawContent: Any
        let isLikelyCode: Bool

        private static let codeIndicators: [String] = [
            "func ", "struct ", "class ", "import ", "let ", "var ", "const ",
            "return ", "=>", "{", "}", "();", "def ", "#include"
        ]

        static func detectIsLikelyCode(_ text: String) -> Bool {
            let sample = text.prefix(2048)
            var score = 0
            for token in codeIndicators where sample.contains(token) {
                score += 1
                if score >= 2 { return true }
            }
            return false
        }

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
            if case .text(let fullText) = type {
                self.isLikelyCode = Self.detectIsLikelyCode(fullText)
            } else {
                self.isLikelyCode = false
            }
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
        let pngData: Data?
        let tiffData: Data?
        let fallbackImage: NSImage?
        let webURL: URL?
        let stringValue: String?
    }

    private struct PendingClipboardPublish {
        let id: UUID
        let type: ClipboardItem.ItemType
        let displayName: String
        let detailText: String
        let preview: NSImage?
        let fallbackIconPath: String?
        let rawContent: Any
    }

    private var workspaceObservers: [NSObjectProtocol] = []
    private let subscriberID = UUID()
    private var maxItems: Int { 8 }
    private let processingQueue = DispatchQueue(label: "com.dynamicnotch.clipboard.processing", qos: .utility)
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false

    private static let clipboardCacheRoot: URL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        .appendingPathComponent("DynamicNotchClipboard", isDirectory: true)

    // MARK: - Initialization

    init(autoStart: Bool = true) {
        isLifecycleStarted = autoStart
        guard autoStart else { return }
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                setupDisplaySleepObservers()
                startMonitoring()
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.setupDisplaySleepObservers()
                self.startMonitoring()
            }
        }
    }

    deinit {
        let id = subscriberID
        Task { @MainActor in
            PasteboardMonitorService.shared.unsubscribe(id: id)
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
    }

    @MainActor
    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if workspaceObservers.isEmpty {
            setupDisplaySleepObservers()
        }
        if !isLifecyclePaused {
            startMonitoring()
        }
    }

    @MainActor
    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        stopMonitoring()
    }

    @MainActor
    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            stopMonitoring()
        } else if isLifecycleStarted {
            startMonitoring()
        }
    }

    // MARK: - Monitoring Engine

    private func setupDisplaySleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let sleepObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stopMonitoring()
            }
        }
        let wakeObs = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.startMonitoring()
            }
        }
        workspaceObservers.append(contentsOf: [sleepObs, wakeObs])
    }

    @MainActor
    func startMonitoring() {
        PasteboardMonitorService.shared.subscribe(id: subscriberID) { [weak self] change in
            self?.handlePasteboardChange(change)
        }
    }

    @MainActor
    func stopMonitoring() {
        PasteboardMonitorService.shared.unsubscribe(id: subscriberID)
    }

    @MainActor
    private func handlePasteboardChange(_ change: SharedPasteboardChange) {
        guard let snapshot = capturePasteboardSnapshot(change) else { return }
        scheduleSnapshotProcessing(snapshot)
    }

    private func scheduleSnapshotProcessing(_ snapshot: PasteboardSnapshot) {
        processingQueue.async { [weak self] in
            self?.processSnapshot(snapshot)
        }
    }

    @MainActor
    private func capturePasteboardSnapshot(_ change: SharedPasteboardChange) -> PasteboardSnapshot? {
        let (discoveredURLs, firstWebURL) = change.readURLs()

        if !discoveredURLs.isEmpty {
            return PasteboardSnapshot(
                discoveredFileURLs: discoveredURLs,
                pngData: nil,
                tiffData: nil,
                fallbackImage: nil,
                webURL: nil,
                stringValue: nil
            )
        }

        // 2. Images (extract compressed bytes lazily; decode/downsample happens off main thread)
        let imagePayload = change.readImagePayload()
        if imagePayload.pngData != nil || imagePayload.tiffData != nil || imagePayload.fallbackImage != nil {
            return PasteboardSnapshot(
                discoveredFileURLs: [],
                pngData: imagePayload.pngData,
                tiffData: imagePayload.tiffData,
                fallbackImage: imagePayload.fallbackImage,
                webURL: firstWebURL,
                stringValue: nil
            )
        }

        // 3. Web URLs or Plain Text
        let stringValue = firstWebURL == nil ? change.readString() : nil
        return PasteboardSnapshot(
            discoveredFileURLs: [],
            pngData: nil,
            tiffData: nil,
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

    static func makePreviewThumbnail(
        url: URL? = nil,
        data: Data? = nil,
        fallbackImage: NSImage? = nil,
        maxPixelSize: Int = 512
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

        guard let fallbackImage,
              let cgImage = fallbackImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let pxW = cgImage.width
        let pxH = cgImage.height
        guard pxW > 0, pxH > 0 else { return fallbackImage }
        let maxPx = CGFloat(maxPixelSize)
        let scale = min(maxPx / CGFloat(pxW), maxPx / CGFloat(pxH), 1.0)
        if scale >= 0.99 {
            return fallbackImage
        }

        let targetW = max(1, Int((CGFloat(pxW) * scale).rounded()))
        let targetH = max(1, Int((CGFloat(pxH) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return fallbackImage
        }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let resizedCG = context.makeImage() else { return fallbackImage }
        return NSImage(cgImage: resizedCG, size: NSSize(width: CGFloat(targetW) / 2.0, height: CGFloat(targetH) / 2.0))
    }

    static func encodePNGData(from sourceData: Data? = nil, fallbackImage: NSImage? = nil) -> Data? {
        if let sourceData, let source = CGImageSourceCreateWithData(sourceData as CFData, nil),
           let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let outData = NSMutableData()
            if let dest = CGImageDestinationCreateWithData(outData, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, cgImage, nil)
                if CGImageDestinationFinalize(dest) {
                    return outData as Data
                }
            }
        }
        if let fallbackImage,
           let cgImage = fallbackImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let outData = NSMutableData()
            if let dest = CGImageDestinationCreateWithData(outData, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, cgImage, nil)
                if CGImageDestinationFinalize(dest) {
                    return outData as Data
                }
            }
        }
        return nil
    }

    static func readPixelDimensions(from data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0 else {
            return nil
        }
        return (w, h)
    }

    private static func persistCompressedImageData(_ data: Data, id: UUID, ext: String) -> URL? {
        let dirURL = clipboardCacheRoot.appendingPathComponent(id.uuidString, isDirectory: true)
        let fileURL = dirURL.appendingPathComponent("image.\(ext)")
        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true, attributes: nil)
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    private static func deletePersistedImages(for items: [ClipboardItem]) {
        let dirURLs: [URL] = items.compactMap { item in
            guard case .image = item.type else { return nil }
            if let stored = item.rawContent as? StoredClipboardImage, let fileURL = stored.fileURL {
                return fileURL.deletingLastPathComponent()
            }
            return clipboardCacheRoot.appendingPathComponent(item.id.uuidString, isDirectory: true)
        }
        guard !dirURLs.isEmpty else { return }
        let fm = FileManager.default
        for dirURL in dirURLs {
            try? fm.removeItem(at: dirURL)
        }
    }

    private func processSnapshot(_ snapshot: PasteboardSnapshot) {
        var pendingItem: PendingClipboardPublish? = nil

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

                var detail = isDir ? (isTurkish ? "Klasör" : "Folder") : firstURL.pathExtension.uppercased()
                if detail.isEmpty { detail = isTurkish ? "Dosya" : "File" }

                var thumbnail: NSImage? = nil
                let imageExtensions = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff"]
                if imageExtensions.contains(firstURL.pathExtension.lowercased()) {
                    thumbnail = Self.makePreviewThumbnail(url: firstURL)
                }

                pendingItem = PendingClipboardPublish(
                    id: UUID(),
                    type: .file(firstURL),
                    displayName: filename,
                    detailText: detail,
                    preview: thumbnail,
                    fallbackIconPath: thumbnail == nil ? firstURL.path : nil,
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

                var thumbnail: NSImage? = nil
                let imageExtensions = ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff"]
                if imageExtensions.contains(firstURL.pathExtension.lowercased()) {
                    thumbnail = Self.makePreviewThumbnail(url: firstURL)
                }

                pendingItem = PendingClipboardPublish(
                    id: UUID(),
                    type: .files(uniqueURLs),
                    displayName: displayName,
                    detailText: detailText,
                    preview: thumbnail,
                    fallbackIconPath: thumbnail == nil ? firstURL.path : nil,
                    rawContent: uniqueURLs
                )
            }
        }
        // 2. Images (Screenshots, copied bitmaps, photos) — stored compressed on disk with low-RAM preview
        else if snapshot.pngData != nil || snapshot.tiffData != nil || snapshot.fallbackImage != nil {
            let compressedBytes: Data?
            let storedType: UTType
            if let png = snapshot.pngData, !png.isEmpty {
                compressedBytes = png
                storedType = .png
            } else if let encodedPNG = Self.encodePNGData(from: snapshot.tiffData, fallbackImage: snapshot.fallbackImage) {
                compressedBytes = encodedPNG
                storedType = .png
            } else if let tiff = snapshot.tiffData, !tiff.isEmpty {
                compressedBytes = tiff
                storedType = .tiff
            } else {
                compressedBytes = nil
                storedType = .png
            }

            if let rawBytes = compressedBytes {
                let itemID = UUID()
                let dims = Self.readPixelDimensions(from: rawBytes)
                let pixelWidth: Int
                let pixelHeight: Int
                if let dims {
                    pixelWidth = dims.width
                    pixelHeight = dims.height
                } else if let fallback = snapshot.fallbackImage {
                    pixelWidth = max(1, Int(fallback.size.width.rounded()))
                    pixelHeight = max(1, Int(fallback.size.height.rounded()))
                } else {
                    pixelWidth = 0
                    pixelHeight = 0
                }

                let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
                let detail = (pixelWidth > 0 && pixelHeight > 0) ? "\(pixelWidth) × \(pixelHeight)" : (isTurkish ? "Görsel" : "Image")
                let previewThumb = Self.makePreviewThumbnail(data: rawBytes, fallbackImage: snapshot.fallbackImage, maxPixelSize: 512)
                let persistedURL = Self.persistCompressedImageData(rawBytes, id: itemID, ext: storedType == .tiff ? "tiff" : "png")
                let stored = StoredClipboardImage(
                    fileURL: persistedURL,
                    inlineData: persistedURL == nil ? rawBytes : nil,
                    utType: storedType,
                    pixelWidth: pixelWidth,
                    pixelHeight: pixelHeight
                )

                pendingItem = PendingClipboardPublish(
                    id: itemID,
                    type: .image,
                    displayName: isTurkish ? "Görüntü" : "Image",
                    detailText: detail,
                    preview: previewThumb,
                    fallbackIconPath: nil,
                    rawContent: stored
                )
            }
        }
        // 3. Web URLs (either as NSURL object or plain text string)
        else if let firstURL = snapshot.webURL {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let host = firstURL.host ?? (isTurkish ? "Web Bağlantısı" : "Web Link")
            pendingItem = PendingClipboardPublish(
                id: UUID(),
                type: .url(firstURL),
                displayName: host,
                detailText: firstURL.absoluteString,
                preview: nil,
                fallbackIconPath: nil,
                rawContent: firstURL
            )
        }
        else if let urlString = snapshot.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                let validURL = URL(string: urlString),
                let scheme = validURL.scheme?.lowercased(),
                (scheme == "http" || scheme == "https") {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let host = validURL.host ?? (isTurkish ? "Web Bağlantısı" : "Web Link")
            pendingItem = PendingClipboardPublish(
                id: UUID(),
                type: .url(validURL),
                displayName: host,
                detailText: urlString,
                preview: nil,
                fallbackIconPath: nil,
                rawContent: validURL
            )
        }
        // 4. Plain / Formatted Text
        else if let text = snapshot.stringValue, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let charCount = clean.count

            var lineCount = 0
            var firstNonEmptyLine: String? = nil
            clean.enumerateLines { line, _ in
                lineCount += 1
                if firstNonEmptyLine == nil {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        firstNonEmptyLine = trimmed
                    }
                }
            }
            lineCount = max(1, lineCount)

            let detail: String
            if isTurkish {
                detail = lineCount > 1 ? "\(lineCount) satır • \(charCount) harf" : "\(charCount) karakter"
            } else {
                detail = lineCount > 1 ? "\(lineCount) lines • \(charCount) chars" : "\(charCount) chars"
            }

            let firstLine = firstNonEmptyLine ?? clean
            let previewText = firstLine.count > 55 ? String(firstLine.prefix(55)) + "…" : firstLine

            pendingItem = PendingClipboardPublish(
                id: UUID(),
                type: .text(clean),
                displayName: previewText,
                detailText: detail,
                preview: nil,
                fallbackIconPath: nil,
                rawContent: clean
            )
        }

        guard let pending = pendingItem else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            var resolvedPreview = pending.preview
            if resolvedPreview == nil, let iconPath = pending.fallbackIconPath {
                let icon = NSWorkspace.shared.icon(forFile: iconPath)
                icon.size = NSSize(width: 128, height: 128)
                resolvedPreview = icon
            }

            let newItem = ClipboardItem(
                id: pending.id,
                type: pending.type,
                displayName: pending.displayName,
                detailText: pending.detailText,
                preview: resolvedPreview,
                rawContent: pending.rawContent
            )

            // Re-copying content that is already in the history: only bring it to the top,
            // without announcing it as a new copy (no `lastCopiedItem` change -> no animation).
            // Images are excluded because identical name/size does not guarantee identical pixels.
            if let existingIndex = self.clipboardItems.firstIndex(where: { Self.isSameContent($0, newItem) }) {
                let existing = self.clipboardItems.remove(at: existingIndex)
                self.clipboardItems.insert(existing, at: 0)
                return
            }

            var droppedItems: [ClipboardItem] = []

            // Remove duplicate if identical content already exists
            self.clipboardItems.removeAll { existing in
                let isDup = existing.displayName == newItem.displayName && existing.detailText == newItem.detailText
                if isDup { droppedItems.append(existing) }
                return isDup
            }

            self.clipboardItems.insert(newItem, at: 0)
            if self.clipboardItems.count > self.maxItems {
                droppedItems.append(contentsOf: self.clipboardItems.dropFirst(self.maxItems))
                self.clipboardItems = Array(self.clipboardItems.prefix(self.maxItems))
            }

            if !droppedItems.isEmpty {
                self.processingQueue.async {
                    Self.deletePersistedImages(for: droppedItems)
                }
            }

            self.lastCopiedItem = newItem
        }
    }

    // MARK: - User Actions

    /// Restores the selected item back to macOS NSPasteboard with appropriate data flavor.
    @MainActor
    func copyBackToClipboard(_ item: ClipboardItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.type {
        case .text(let str):
            pasteboard.setString(str, forType: .string)
        case .image:
            if let stored = item.rawContent as? StoredClipboardImage {
                let data: Data?
                if let fileURL = stored.fileURL, let diskData = try? Data(contentsOf: fileURL) {
                    data = diskData
                } else {
                    data = stored.inlineData
                }
                if let data {
                    pasteboard.setData(data, forType: stored.utType == .tiff ? .tiff : .png)
                }
            } else if let image = item.rawContent as? NSImage {
                pasteboard.writeObjects([image])
                if let pngData = Self.encodePNGData(fallbackImage: image) {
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

        PasteboardMonitorService.shared.ignoreChangeCount(pasteboard.changeCount, for: subscriberID)
    }

    func removeItem(_ item: ClipboardItem) {
        clipboardItems.removeAll { $0.id == item.id }
        if lastCopiedItem?.id == item.id {
            lastCopiedItem = clipboardItems.first
        }
        processingQueue.async {
            Self.deletePersistedImages(for: [item])
        }
    }

    func clearAll() {
        let removed = clipboardItems
        clipboardItems.removeAll()
        lastCopiedItem = nil
        if !removed.isEmpty {
            processingQueue.async {
                Self.deletePersistedImages(for: removed)
            }
        }
    }
}
