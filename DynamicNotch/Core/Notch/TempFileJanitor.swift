// TempFileJanitor.swift
// DynamicNotch / Core / Notch
//
// Background cleanup helper for DynamicNotch-owned temporary OCR, screenshot, and clipboard files.

import Foundation

enum TempFileJanitor {
    static let ownedPrefixes = ["DynamicNotch_OCR_", "DynamicNotch_MockSS_", "Screenshot_Clipboard_"]
    static let clipboardDirectoryName = "DynamicNotchClipboard"

    static func pruneStaleFilesAsync(
        transientMaxAge: TimeInterval = 3600,
        clipboardMaxAge: TimeInterval = 24 * 3600
    ) {
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            let now = Date()
            let resourceKeys: Set<URLResourceKey> = [.contentModificationDateKey, .creationDateKey]

            let tempRoot = fm.temporaryDirectory
            if let tempEntries = try? fm.contentsOfDirectory(
                at: tempRoot,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsSubdirectoryDescendants]
            ) {
                for entry in tempEntries {
                    let name = entry.lastPathComponent
                    guard ownedPrefixes.contains(where: { name.hasPrefix($0) }) else { continue }
                    if isExpired(entry, maxAge: transientMaxAge, now: now, keys: resourceKeys) {
                        try? fm.removeItem(at: entry)
                    }
                }
            }

            let clipboardTempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent(clipboardDirectoryName, isDirectory: true)
            if let clipboardEntries = try? fm.contentsOfDirectory(
                at: clipboardTempDir,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsSubdirectoryDescendants]
            ) {
                for entry in clipboardEntries where isExpired(entry, maxAge: clipboardMaxAge, now: now, keys: resourceKeys) {
                    try? fm.removeItem(at: entry)
                }
            }
        }
    }

    static func cleanAllOwnedTempFiles() {
        let fm = FileManager.default
        let clipboardTempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(clipboardDirectoryName, isDirectory: true)
        if fm.fileExists(atPath: clipboardTempDir.path) {
            try? fm.removeItem(at: clipboardTempDir)
        }

        let tempRoot = fm.temporaryDirectory
        if let tempEntries = try? fm.contentsOfDirectory(
            at: tempRoot,
            includingPropertiesForKeys: nil,
            options: [.skipsSubdirectoryDescendants]
        ) {
            for entry in tempEntries {
                let name = entry.lastPathComponent
                if ownedPrefixes.contains(where: { name.hasPrefix($0) }) {
                    try? fm.removeItem(at: entry)
                }
            }
        }
    }

    private static func isExpired(
        _ url: URL,
        maxAge: TimeInterval,
        now: Date,
        keys: Set<URLResourceKey>
    ) -> Bool {
        guard let values = try? url.resourceValues(forKeys: keys),
              let timestamp = values.contentModificationDate ?? values.creationDate else {
            return false
        }
        return now.timeIntervalSince(timestamp) > maxAge
    }
}
