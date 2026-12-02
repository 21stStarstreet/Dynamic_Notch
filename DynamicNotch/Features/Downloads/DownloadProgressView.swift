// DownloadProgressView.swift
// DynamicNotch / Features / Downloads
//
// Apple-grade LiveActivity download progress view.
// In compact mode: Displays the first-started download on leading and trailing wings.
// In expanded mode: Lists all active downloads in chronological order with the
// first-started download on top, complete with real-time speed, byte counters,
// file badges, and individual GPU-accelerated progress bars.

import SwiftUI

struct DownloadProgressView: View {

    let primary: DownloadItem
    let allDownloads: [DownloadItem]

    init(item: DownloadItem) {
        self.primary = item
        self.allDownloads = [item]
    }

    init(primary: DownloadItem, allDownloads: [DownloadItem] = []) {
        self.primary = primary
        self.allDownloads = allDownloads.isEmpty ? [primary] : allDownloads
    }

    var body: some View {
        if allDownloads.count <= 1 {
            singleItemView(primary)
        } else {
            multiItemListView
        }
    }

    // MARK: - Single Download View (Classic Phase 2 Layout)

    private func singleItemView(_ item: DownloadItem) -> some View {
        let clampedProgress = min(max(item.progress, 0.0), 1.0)
        let percentageInt = Int(round(clampedProgress * 100))
        let speedText = DownloadObserver.formatSpeed(item.speedBytesPerSec)
        let iconName = Self.fileIcon(for: item.filename)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 11) {
                // Left: 34×34 File Type Badge
                ZStack {
                    Circle()
                        .fill(Color.notchBlue.opacity(0.18))
                        .frame(width: 34, height: 34)

                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.notchBlue)
                }

                // Middle: Filename and Folder / Byte Stack
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(item.filename)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer(minLength: 6)

                        if item.totalBytes > 0 {
                            Text("%\(percentageInt)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.notchBlue)
                                .contentTransition(.numericText())
                                .layoutPriority(1)
                                .fixedSize()
                        } else {
                            Text(Self.formatBytes(item.downloadedBytes))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.notchBlue)
                                .contentTransition(.numericText())
                                .layoutPriority(1)
                                .fixedSize()
                        }
                    }

                    HStack(spacing: 6) {
                        Text(subtitleText(for: item))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 8)

                        Text(speedText)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(1)
                            .layoutPriority(1)
                            .fixedSize()
                    }
                }
            }

            // Bottom: Full-Width GPU-Accelerated Progress Bar
            ProgressBarView(
                progress: clampedProgress,
                tint: .notchBlue,
                isIndeterminate: item.totalBytes <= 0
            )
            .frame(height: 3.5)
        }
    }

    // MARK: - Multi-Download List View (First started on top, sorted chronologically)

    private var multiItemListView: some View {
        Group {
            if allDownloads.count <= 3 {
                VStack(spacing: 7) {
                    ForEach(Array(allDownloads.enumerated()), id: \.element.id) { index, download in
                        DownloadItemRow(item: download, isFirst: index == 0)
                        if index < allDownloads.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.08))
                                .frame(height: 0.6)
                        }
                    }
                }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 7) {
                        ForEach(Array(allDownloads.enumerated()), id: \.element.id) { index, download in
                            DownloadItemRow(item: download, isFirst: index == 0)
                            if index < allDownloads.count - 1 {
                                Rectangle()
                                    .fill(Color.white.opacity(0.08))
                                    .frame(height: 0.6)
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
                .onHover { hovering in
                    NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
                }
            }
        }
    }

    private func subtitleText(for item: DownloadItem) -> String {
        if item.totalBytes > 0 && item.downloadedBytes > 0 {
            return "\(item.sourceFolderName) • \(Self.formatBytes(item.downloadedBytes)) / \(Self.formatBytes(item.totalBytes))"
        } else if item.downloadedBytes > 0 {
            return "\(item.sourceFolderName) • \(Self.formatBytes(item.downloadedBytes))"
        } else {
            return item.sourceFolderName
        }
    }

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        formatter.countStyle = .file
        return formatter
    }()

    static func formatBytes(_ bytes: Int64) -> String {
        byteFormatter.string(fromByteCount: bytes)
    }

    // MARK: - Smart File Type SF Symbol Mapper

    static func fileIcon(for filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf":
            return "doc.fill"
        case "zip", "rar", "7z", "tar", "gz", "bz2", "xz":
            return "archivebox.fill"
        case "mp4", "mov", "avi", "mkv", "webm", "m4v":
            return "film.fill"
        case "mp3", "aac", "flac", "wav", "m4a", "ogg":
            return "music.note"
        case "jpg", "jpeg", "png", "gif", "heic", "webp", "svg", "tiff":
            return "photo.fill"
        case "dmg", "pkg", "iso":
            return "externaldrive.fill"
        case "swift", "py", "js", "ts", "html", "css", "json", "c", "cpp", "rs", "go", "rb", "sh":
            return "chevron.left.forwardslash.chevron.right"
        case "app":
            return "app.dashed"
        default:
            return "doc.fill"
        }
    }
}

// MARK: - Download Item Row (Compact Multi-Item Row for DynamicNotch List)

struct DownloadItemRow: View {

    let item: DownloadItem
    var isFirst: Bool = false

    private var clampedProgress: Double {
        min(max(item.progress, 0.0), 1.0)
    }

    private var percentageInt: Int {
        Int(round(clampedProgress * 100))
    }

    private var speedText: String {
        DownloadObserver.formatSpeed(item.speedBytesPerSec)
    }

    private var iconName: String {
        DownloadProgressView.fileIcon(for: item.filename)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                // Left: 24×24 File Type Badge with subtle rounded squircle
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.notchBlue.opacity(0.18))
                        .frame(width: 24, height: 24)

                    Image(systemName: iconName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.notchBlue)
                }

                // Middle: Filename and Speed/Bytes
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.filename)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer(minLength: 4)

                        if item.totalBytes > 0 {
                            Text("%\(percentageInt)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundColor(.notchBlue)
                                .contentTransition(.numericText())
                                .layoutPriority(1)
                                .fixedSize()
                        } else {
                            Text(DownloadProgressView.formatBytes(item.downloadedBytes))
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundColor(.notchBlue)
                                .contentTransition(.numericText())
                                .layoutPriority(1)
                                .fixedSize()
                        }
                    }

                    HStack(spacing: 6) {
                        Text(subtitleText)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(.white.opacity(0.50))
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 6)

                        Text(speedText)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.80))
                            .lineLimit(1)
                            .layoutPriority(1)
                            .fixedSize()
                    }
                }
            }

            // Bottom: GPU-accelerated progress bar
            ProgressBarView(
                progress: clampedProgress,
                tint: .notchBlue,
                isIndeterminate: item.totalBytes <= 0
            )
            .frame(height: 2.8)
        }
        .padding(.vertical, 1)
    }

    private var subtitleText: String {
        if item.totalBytes > 0 && item.downloadedBytes > 0 {
            return "\(item.sourceFolderName) • \(DownloadProgressView.formatBytes(item.downloadedBytes)) / \(DownloadProgressView.formatBytes(item.totalBytes))"
        } else if item.downloadedBytes > 0 {
            return "\(item.sourceFolderName) • \(DownloadProgressView.formatBytes(item.downloadedBytes))"
        } else {
            return item.sourceFolderName
        }
    }
}
