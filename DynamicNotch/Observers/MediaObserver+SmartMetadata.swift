// MediaObserver+SmartMetadata.swift
// DynamicNotch / Observers

import Foundation
import AppKit
import SwiftUI
import AVFoundation

extension MediaObserver {

    // MARK: - Smart Metadata & YouTube Engine

    struct ParsedTrackMetadata {
        var title: String
        var artist: String
        var album: String
        var appName: String
        var artwork: NSImage?
        var accentColor: Color?
    }

    func parseMediaMetadata(
        rawTitle: String,
        rawArtist: String,
        rawAlbum: String,
        appName: String,
        app: NSRunningApplication?,
        dict: [String: Any],
        assetURL: URL?,
        existingArtwork: NSImage?
    ) -> ParsedTrackMetadata {
        let bundleID = app?.bundleIdentifier ?? ""
        let isBrowser = Self.browserBundleIDs.contains(bundleID) ||
            ["Safari", "Chrome", "Arc", "Brave", "Edge", "Firefox", "Opera", "Vivaldi", "Orion"].contains {
                appName.localizedCaseInsensitiveContains($0)
            }

        let isYouTubeApp = appName.localizedCaseInsensitiveContains("YouTube") ||
                           bundleID.localizedCaseInsensitiveContains("YouTube")
        let titleHasYT = rawTitle.localizedCaseInsensitiveContains("youtube")
        let albumHasYT = rawAlbum.localizedCaseInsensitiveContains("youtube")
        let artistHasYT = rawArtist.localizedCaseInsensitiveContains("youtube")
        let urlHasYT = (assetURL?.absoluteString ?? "").localizedCaseInsensitiveContains("youtube.com") ||
                       (assetURL?.absoluteString ?? "").localizedCaseInsensitiveContains("youtu.be")
        let ytContext = getYouTubeContext()
        let hasRecentYTTab = (ytContext.url != nil)

        var effectiveAssetURL = assetURL
        let isYouTube = isYouTubeApp || (isBrowser && (titleHasYT || albumHasYT || artistHasYT || urlHasYT || hasRecentYTTab))
        if isYouTube && effectiveAssetURL == nil {
            effectiveAssetURL = ytContext.url
        }

        if isYouTube {
            var cleanTitle = rawTitle

            // 0. Strip leading notification badge like "(1) ", "(129) "
            if let badgeRegex = Self.leadingBadgeRegex {
                cleanTitle = badgeRegex.stringByReplacingMatches(
                    in: cleanTitle,
                    options: [],
                    range: NSRange(location: 0, length: cleanTitle.utf16.count),
                    withTemplate: ""
                )
            }

            // 1. Strip YouTube and browser title suffixes
            let ytSuffixes = [
                " - YouTube Music", " – YouTube Music", " — YouTube Music",
                " - YouTube", " – YouTube", " — YouTube",
                " | YouTube", " · YouTube",
                " - Google Chrome", " - Safari", " - Arc", " - Brave", " - Firefox", " - Microsoft Edge"
            ]
            for suffix in ytSuffixes {
                if let range = cleanTitle.range(of: suffix, options: .caseInsensitive) {
                    cleanTitle.removeSubrange(range)
                }
            }
            cleanTitle = cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)

            // 2. Strip video clutter tags like (Official Music Video), (Official Audio), [Video], etc.
            for regex in Self.clutterTagRegexes {
                cleanTitle = regex.stringByReplacingMatches(
                    in: cleanTitle,
                    options: [],
                    range: NSRange(location: 0, length: cleanTitle.utf16.count),
                    withTemplate: ""
                ).trimmingCharacters(in: .whitespacesAndNewlines)
            }

            // 3. Separate Artist & Track if formatted as "Artist - Title"
            var cleanArtist = rawArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            let isGenericArtist = cleanArtist.isEmpty ||
                                  cleanArtist == appName ||
                                  cleanArtist.localizedCaseInsensitiveContains("youtube") ||
                                  isBrowser

            if isGenericArtist {
                let delimiters = [" - ", " – ", " — "]
                for delimiter in delimiters {
                    if cleanTitle.contains(delimiter) {
                        let parts = cleanTitle.components(separatedBy: delimiter)
                        if parts.count >= 2 {
                            cleanArtist = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                            cleanTitle = parts.dropFirst().joined(separator: delimiter).trimmingCharacters(in: .whitespacesAndNewlines)
                            break
                        }
                    }
                }
                if cleanArtist.isEmpty || cleanArtist == appName || cleanArtist.localizedCaseInsensitiveContains("youtube") {
                    cleanArtist = "YouTube"
                }
            }

            if cleanTitle.isEmpty {
                cleanTitle = "YouTube Oynatılıyor"
            }

            let isYTMusic = rawAlbum.localizedCaseInsensitiveContains("Music") ||
                            rawTitle.localizedCaseInsensitiveContains("Music") ||
                            appName.localizedCaseInsensitiveContains("Music")
            let targetAppName = isYTMusic ? "YouTube Music" : "YouTube"
            let ytRed = Color(red: 1.0, green: 0.13, blue: 0.13)

            // 4. Resolve / Download Artwork
            var resolvedArtwork = existingArtwork
            let candidateStrings: [String] = [
                effectiveAssetURL?.absoluteString ?? "",
                dict["kMRMediaRemoteNowPlayingInfoContentItemIdentifier"] as? String ?? "",
                dict["kMRMediaRemoteNowPlayingInfoUniqueIdentifier"] as? String ?? "",
                dict["kMRMediaRemoteNowPlayingInfoExternalContentIdentifier"] as? String ?? ""
            ]

            var foundVideoID: String? = nil
            if let regex = Self.youtubeVideoIDRegex {
                for str in candidateStrings where !str.isEmpty {
                    let range = NSRange(location: 0, length: str.utf16.count)
                    if let match = regex.firstMatch(in: str, options: [], range: range), match.numberOfRanges > 1 {
                        let idRange = match.range(at: 1)
                        if let swiftRange = Range(idRange, in: str) {
                            foundVideoID = String(str[swiftRange])
                            break
                        }
                    }
                }
            }

            let ytCacheKey = "YouTube-\(foundVideoID ?? "\(cleanArtist)-\(cleanTitle)")"
            if let cached = cachedArtwork(for: ytCacheKey) {
                resolvedArtwork = cached
            } else if let vID = foundVideoID {
                fetchYouTubeThumbnail(videoID: vID, cacheKey: ytCacheKey)
                fetchYouTubeDuration(videoID: vID)
            }

            if resolvedArtwork == nil {
                resolvedArtwork = generateYouTubeArtwork(isMusic: isYTMusic)
                if let resolvedArtwork {
                    storeArtwork(resolvedArtwork, for: ytCacheKey)
                }
            }

            return ParsedTrackMetadata(
                title: cleanTitle,
                artist: cleanArtist,
                album: rawAlbum.isEmpty ? targetAppName : rawAlbum,
                appName: targetAppName,
                artwork: resolvedArtwork,
                accentColor: ytRed
            )
        }

        // Generic Browser Media (SoundCloud, web podcasts, Twitch, etc.)
        if isBrowser {
            var cleanTitle = rawTitle
            let browserSuffixes = [" - Google Chrome", " - Safari", " - Arc", " - Brave", " - Firefox", " - Microsoft Edge"]
            for suffix in browserSuffixes {
                if let range = cleanTitle.range(of: suffix, options: .caseInsensitive) {
                    cleanTitle.removeSubrange(range)
                }
            }
            cleanTitle = cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)

            var cleanArtist = rawArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleanArtist.isEmpty || cleanArtist == appName {
                let delimiters = [" - ", " – ", " — "]
                for delimiter in delimiters {
                    if cleanTitle.contains(delimiter) {
                        let parts = cleanTitle.components(separatedBy: delimiter)
                        if parts.count >= 2 {
                            cleanArtist = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                            cleanTitle = parts.dropFirst().joined(separator: delimiter).trimmingCharacters(in: .whitespacesAndNewlines)
                            break
                        }
                    }
                }
            }
            if cleanArtist.isEmpty {
                cleanArtist = appName
            }
            if cleanTitle.isEmpty {
                cleanTitle = "\(appName) Oynatılıyor"
            }

            return ParsedTrackMetadata(
                title: cleanTitle,
                artist: cleanArtist,
                album: rawAlbum,
                appName: appName,
                artwork: existingArtwork ?? app?.icon,
                accentColor: nil
            )
        }

        // Standard Players (Apple Music, Spotify, QuickTime, VLC, IINA, etc.)
        var finalTitle = rawTitle
        var finalArtist = rawArtist

        if let rawURL = assetURL {
            let fileURL = (rawURL as NSURL).filePathURL ?? rawURL
            if fileURL.isFileURL {
                let filename = fileURL.deletingPathExtension().lastPathComponent
                if finalTitle.isEmpty {
                    if filename.contains(" - ") {
                        let parts = filename.components(separatedBy: " - ")
                        finalArtist = parts[0].trimmingCharacters(in: .whitespaces)
                        finalTitle  = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
                    } else {
                        finalTitle = filename
                    }
                }
                if finalArtist.isEmpty {
                    finalArtist = appName
                }
            }
        }

        if finalTitle.isEmpty {
            finalTitle = "\(appName) Oynatılıyor"
        }
        if finalArtist.isEmpty {
            finalArtist = appName
        }

        var resolvedArtwork = existingArtwork
        if resolvedArtwork == nil, let rawURL = assetURL {
            let fileURL = (rawURL as NSURL).filePathURL ?? rawURL
            if fileURL.isFileURL {
                let assetCacheKey = "Asset-\(fileURL.path)"
                if let cached = cachedArtwork(for: assetCacheKey) {
                    resolvedArtwork = cached
                } else {
                    Task { [weak self] in
                        guard let self else { return }
                        let asset = AVURLAsset(url: fileURL)
                        if let items = try? await asset.load(.commonMetadata) {
                            for item in items {
                                if item.commonKey?.rawValue == "artwork" {
                                    if let data = try? await item.load(.dataValue), let image = Self.decodeDownsampledArtwork(from: data) {
                                        _ = image.dominantAccentColor()
                                        self.storeArtwork(image, for: assetCacheKey)
                                        await MainActor.run { [weak self] in
                                            guard let self else { return }
                                            if var track = self.currentTrack {
                                                track.setArtwork(image)
                                                self.setCurrentTrack(track, updateLifecycle: false)
                                            }
                                        }
                                        break
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        if resolvedArtwork == nil {
            let appIconKey = "AppIcon-\(app?.bundleIdentifier ?? appName)"
            if let cachedIcon = cachedArtwork(for: appIconKey) {
                resolvedArtwork = cachedIcon
            } else if let icon = app?.icon {
                storeArtwork(icon, for: appIconKey)
                resolvedArtwork = icon
            }
        }

        return ParsedTrackMetadata(
            title: finalTitle,
            artist: finalArtist,
            album: rawAlbum,
            appName: appName,
            artwork: resolvedArtwork,
            accentColor: nil
        )
    }

    func fetchYouTubeThumbnail(videoID: String, cacheKey: String) {
        guard let url = URL(string: "https://img.youtube.com/vi/\(videoID)/hqdefault.jpg") else { return }

        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            guard let self, let data, error == nil, let image = Self.decodeDownsampledArtwork(from: data) else { return }
            _ = image.dominantAccentColor()
            self.storeArtwork(image, for: cacheKey)

            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if var track = self.currentTrack, track.appName.contains("YouTube") {
                        track.setArtwork(image)
                        self.setCurrentTrack(track, updateLifecycle: false)
                    }
                }
            }
        }.resume()
    }

    func fetchYouTubeDuration(videoID: String) {
        guard beginYouTubeDurationFetch(for: videoID) else { return }
        guard let url = URL(string: "https://www.youtube.com/watch?v=\(videoID)") else {
            endYouTubeDurationFetch(for: videoID)
            return
        }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            guard let self else { return }
            defer { self.endYouTubeDurationFetch(for: videoID) }

            guard let data, error == nil,
                  let html = String(data: data, encoding: .utf8) else { return }

            var durationSeconds: TimeInterval = 0
            let fullRange = NSRange(location: 0, length: html.utf16.count)
            if let regex = Self.approxDurationRegex,
               let match = regex.firstMatch(in: html, range: fullRange),
               match.numberOfRanges > 1,
               let r = Range(match.range(at: 1), in: html),
               let ms = Double(html[r]) {
                durationSeconds = ms / 1000.0
            } else if let regex = Self.lengthSecondsRegex,
                      let match = regex.firstMatch(in: html, range: fullRange),
                      match.numberOfRanges > 1,
                      let r = Range(match.range(at: 1), in: html),
                      let sec = Double(html[r]) {
                durationSeconds = sec
            }

            if durationSeconds > 0 {
                self.storeYouTubeDuration(durationSeconds, for: videoID)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if var track = self.currentTrack, track.appName.contains("YouTube") {
                            track.duration = durationSeconds
                            self.setCurrentTrack(track, updateLifecycle: false)
                        }
                    }
                }
            } else {
                // Mark live streams / unknown duration as -1 to avoid repeated 500 KB+ HTML fetches
                self.storeYouTubeDuration(-1, for: videoID)
            }
        }.resume()
    }

    func generateYouTubeArtwork(isMusic: Bool = false) -> NSImage {
        let width = 128
        let height = 128
        let size = NSSize(width: width, height: height)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return NSImage(size: size)
        }

        let bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        let roundedPath = CGPath(roundedRect: bounds, cornerWidth: 28, cornerHeight: 28, transform: nil)

        // Linear gradient (-45 deg: top-left to bottom-right) clipped inside rounded rect
        context.saveGState()
        context.addPath(roundedPath)
        context.clip()
        let gradColors = [
            CGColor(colorSpace: colorSpace, components: [1.0, 0.13, 0.13, 1.0])!,
            CGColor(colorSpace: colorSpace, components: [0.82, 0.05, 0.05, 1.0])!
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 1.0]) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: CGFloat(height)),
                end: CGPoint(x: CGFloat(width), y: 0),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        context.restoreGState()

        // Subtle highlight ring (Apple HIG style)
        context.saveGState()
        context.addPath(roundedPath)
        context.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.18])!)
        context.setLineWidth(1.5)
        context.strokePath()
        context.restoreGState()

        let cx = CGFloat(width) / 2.0
        let cy = CGFloat(height) / 2.0

        if isMusic {
            context.saveGState()
            context.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.35])!)
            context.setLineWidth(4.0)
            context.strokeEllipse(in: CGRect(x: 28, y: 28, width: 72, height: 72))
            context.restoreGState()

            context.setFillColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 1.0])!)
            context.beginPath()
            context.move(to: CGPoint(x: cx - 11, y: cy - 18))
            context.addLine(to: CGPoint(x: cx + 19, y: cy))
            context.addLine(to: CGPoint(x: cx - 11, y: cy + 18))
            context.closePath()
            context.fillPath()
        } else {
            context.setFillColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 1.0])!)
            context.beginPath()
            context.move(to: CGPoint(x: cx - 14, y: cy - 23))
            context.addLine(to: CGPoint(x: cx + 23, y: cy))
            context.addLine(to: CGPoint(x: cx - 14, y: cy + 23))
            context.closePath()
            context.fillPath()
        }

        guard let cgImage = context.makeImage() else {
            return NSImage(size: size)
        }
        return NSImage(cgImage: cgImage, size: size)
    }

    func handlePlaybackStateChange(isPlaying: Bool) {
        if isPlaying {
            cancelPauseTimeout()
        } else {
            updatePauseTimeout(isPlaying: false)
        }
    }

}
