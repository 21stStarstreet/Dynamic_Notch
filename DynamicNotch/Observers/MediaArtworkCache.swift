// MediaArtworkCache.swift
// DynamicNotch / Observers
//
// Thread-safe downsampled artwork cache and SHA256-deduplicated MediaRemote decoder.

import Foundation
import AppKit
import ImageIO
import CryptoKit

final class MediaArtworkCache: @unchecked Sendable {

    static let maxCachedArtworkPixelSize: Int = 256

    private let cacheLock = NSLock()
    private var artworkCache: [String: NSImage] = [:]
    private var lastMRArtworkDigest: Data? = nil
    private var lastMRArtworkImage: NSImage? = nil

    func cachedArtwork(for key: String) -> NSImage? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return artworkCache[key]
    }

    func storeArtwork(_ image: NSImage, for key: String) {
        let downsampled = Self.downsampleArtworkIfNeeded(image)
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if artworkCache.count > 24 {
            artworkCache.removeAll(keepingCapacity: true)
        }
        artworkCache[key] = downsampled
    }

    func resolveMediaRemoteArtwork(from data: Data?) -> NSImage? {
        guard let data, !data.isEmpty else { return nil }
        let digest = Data(SHA256.hash(data: data))
        cacheLock.lock()
        if lastMRArtworkDigest == digest, let existing = lastMRArtworkImage {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()

        guard let decoded = Self.decodeDownsampledArtwork(from: data) else { return nil }
        _ = decoded.dominantAccentColor()
        cacheLock.lock()
        lastMRArtworkDigest = digest
        lastMRArtworkImage = decoded
        cacheLock.unlock()
        return decoded
    }

    func clearLastMediaRemoteArtwork() {
        cacheLock.lock()
        lastMRArtworkDigest = nil
        lastMRArtworkImage = nil
        cacheLock.unlock()
    }

    static func decodeDownsampledArtwork(
        from data: Data,
        maxPixelSize: Int = maxCachedArtworkPixelSize
    ) -> NSImage? {
        if let source = CGImageSourceCreateWithData(data as CFData, nil) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: CGFloat(cgImage.width) / 2.0, height: CGFloat(cgImage.height) / 2.0)
                )
            }
        }
        return NSImage(data: data).map { downsampleArtworkIfNeeded($0, maxPixelSize: maxPixelSize) }
    }

    static func downsampleArtworkIfNeeded(
        _ image: NSImage,
        maxPixelSize: Int = maxCachedArtworkPixelSize
    ) -> NSImage {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return image
        }
        let pxW = cgImage.width
        let pxH = cgImage.height
        guard pxW > 0, pxH > 0, max(pxW, pxH) > maxPixelSize else {
            return image
        }
        let scale = CGFloat(maxPixelSize) / CGFloat(max(pxW, pxH))
        let targetW = max(1, Int((CGFloat(pxW) * scale).rounded()))
        let targetH = max(1, Int((CGFloat(pxH) * scale).rounded()))
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let resizedCG = ctx.makeImage() else {
            return image
        }
        return NSImage(
            cgImage: resizedCG,
            size: NSSize(width: CGFloat(targetW) / 2.0, height: CGFloat(targetH) / 2.0)
        )
    }
}
