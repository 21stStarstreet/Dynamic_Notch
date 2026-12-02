// NSImage+Extensions.swift
// DynamicNotch / Utilities / Extensions
//
// Extracts a vibrant, readable accent color from album artwork so the
// Now Playing progress bar and audio visualizer adapt to the current track.

import AppKit
import ObjectiveC

private final class DominantAccentColorBox {
    let color: NSColor?
    init(_ color: NSColor?) {
        self.color = color
    }
}

private enum DominantAccentColorCache {
    static let lock = NSLock()
    nonisolated(unsafe) static var assocKey: UInt8 = 0
}

private final class AmbientGlowThumbnailBox {
    let image: NSImage
    init(_ image: NSImage) {
        self.image = image
    }
}

private enum AmbientGlowThumbnailCache {
    static let lock = NSLock()
    nonisolated(unsafe) static var assocKey: UInt8 = 0
}

extension NSImage {

    /// Computes a vibrant accent color from the receiver, ensuring minimum
    /// brightness and saturation so it remains visible against the black notch.
    /// Results are cached per `NSImage` instance so repeated UI redraws are O(1).
    func dominantAccentColor() -> NSColor? {
        DominantAccentColorCache.lock.lock()
        let cachedBox = objc_getAssociatedObject(self, &DominantAccentColorCache.assocKey) as? DominantAccentColorBox
        DominantAccentColorCache.lock.unlock()
        if let cachedBox {
            return cachedBox.color
        }

        let computed = computeDominantAccentColor()

        DominantAccentColorCache.lock.lock()
        objc_setAssociatedObject(
            self,
            &DominantAccentColorCache.assocKey,
            DominantAccentColorBox(computed),
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        DominantAccentColorCache.lock.unlock()

        return computed
    }

    private func computeDominantAccentColor() -> NSColor? {
        guard let cgImage = self.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let sampleSize = 16
        var rawData = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &rawData,
                  width: sampleSize,
                  height: sampleSize,
                  bitsPerComponent: 8,
                  bytesPerRow: sampleSize * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        var totalR: CGFloat = 0
        var totalG: CGFloat = 0
        var totalB: CGFloat = 0
        var weightSum: CGFloat = 0

        for i in stride(from: 0, to: rawData.count, by: 4) {
            let r = CGFloat(rawData[i])     / 255.0
            let g = CGFloat(rawData[i + 1]) / 255.0
            let b = CGFloat(rawData[i + 2]) / 255.0

            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let saturation = maxC > 0 ? (maxC - minC) / maxC : 0
            // Weight vibrant pixels higher than grey/black/white pixels
            let weight = 0.2 + saturation * 2.0

            totalR += r * weight
            totalG += g * weight
            totalB += b * weight
            weightSum += weight
        }

        guard weightSum > 0 else { return nil }

        let baseColor = NSColor(
            srgbRed: totalR / weightSum,
            green:   totalG / weightSum,
            blue:    totalB / weightSum,
            alpha:   1.0
        )

        var hue: CGFloat = 0
        var sat: CGFloat = 0
        var bri: CGFloat = 0
        var alp: CGFloat = 0
        baseColor.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alp)

        // Ensure high contrast on pitch-black background
        let adjustedSat = max(sat, 0.55)
        let adjustedBri = max(bri, 0.85)

        return NSColor(hue: hue, saturation: adjustedSat, brightness: adjustedBri, alpha: 1.0)
    }

    /// Downscales album artwork to a lightweight <=48px thumbnail cached per `NSImage`
    /// instance so ambient background blurs don't run GPU passes on full-resolution art.
    func ambientGlowThumbnail() -> NSImage {
        AmbientGlowThumbnailCache.lock.lock()
        let cachedBox = objc_getAssociatedObject(self, &AmbientGlowThumbnailCache.assocKey) as? AmbientGlowThumbnailBox
        AmbientGlowThumbnailCache.lock.unlock()
        if let cachedBox {
            return cachedBox.image
        }

        let thumbnail = computeAmbientGlowThumbnail() ?? self

        AmbientGlowThumbnailCache.lock.lock()
        objc_setAssociatedObject(
            self,
            &AmbientGlowThumbnailCache.assocKey,
            AmbientGlowThumbnailBox(thumbnail),
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        AmbientGlowThumbnailCache.lock.unlock()

        return thumbnail
    }

    private func computeAmbientGlowThumbnail() -> NSImage? {
        guard let cgImage = self.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let srcW = cgImage.width
        let srcH = cgImage.height
        guard srcW > 0, srcH > 0 else { return nil }
        if srcW <= 48 && srcH <= 48 {
            return self
        }

        let maxDim = 48.0
        let scale = min(maxDim / Double(srcW), maxDim / Double(srcH))
        let dstW = max(1, Int((Double(srcW) * scale).rounded()))
        let dstH = max(1, Int((Double(srcH) * scale).rounded()))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: nil,
            width: dstW,
            height: dstH,
            bitsPerComponent: 8,
            bytesPerRow: dstW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: dstW, height: dstH))
        guard let scaledCGImage = context.makeImage() else {
            return nil
        }
        return NSImage(cgImage: scaledCGImage, size: NSSize(width: dstW, height: dstH))
    }
}
