//
//  MediaTileView.swift
//  DynamicNotch
//
//  Media player Control Center tile and transport button across compact and wide sizes.
//

import SwiftUI
import AppKit

// MARK: - 2. Flagship Media Player Widget (2x2 / 2x1 / 4x1)

struct MediaTileContent: View {
    @ObservedObject var mediaObserver: MediaObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var track: NowPlayingInfo? { mediaObserver.currentTrack }
    private var tint: Color { track?.accentColor ?? ControlModuleKind.mediaPlayer.accentColor }

    var body: some View {
        ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: tint,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            ZStack {
                ambientArtworkGlow

                switch gridSize {
                case .w2h2:
                    w2h2Body
                case .w3h2, .w4h2:
                    landscapeWideBody
                case .w2h1:
                    w2h1Body
                case .w3h1:
                    w3h1Body
                case .w4h1:
                    w4h1Body
                default:
                    w2h1Body
                }
            }
            .clipShape(LiquidGlassTileShape(gridSize: gridSize, cellSize: cellSize))
        }
    }

    @ViewBuilder
    private var ambientArtworkGlow: some View {
        if let img = track?.artwork {
            Image(nsImage: img.ambientGlowThumbnail())
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: tileSize.width * 0.75, height: tileSize.height * 0.75)
                .clipped()
                .blur(radius: 12)
                .opacity(0.28)
                .frame(width: tileSize.width, height: tileSize.height, alignment: .topLeading)
                .allowsHitTesting(false)
        } else if track != nil {
            RadialGradient(
                colors: [tint.opacity(0.16), .clear],
                center: .topLeading,
                startRadius: 4,
                endRadius: tileSize.width * 0.8
            )
            .allowsHitTesting(false)
        }
    }

    private func artworkView(size: CGFloat, cornerRadius: CGFloat) -> some View {
        ZStack {
            if let img = track?.artwork {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.45), Color.white.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.44, weight: .semibold))
                            .foregroundColor(.white.opacity(0.88))
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
        )
    }

    private var w2h2Body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top Row: Concentric Album Art + Live Audio Waveform / AirPlay Orb
            HStack(alignment: .top, spacing: 0) {
                Button {
                    onExecute()
                } label: {
                    artworkView(size: 38, cornerRadius: 12)
                }
                .buttonStyle(ControlTilePressStyle())

                Spacer(minLength: 4)

                ZStack {
                    Circle()
                        .fill(Color.white.opacity(track != nil ? 0.07 : 0.06))
                        .frame(width: 26, height: 26)

                    if let track {
                        AudioVisualizerView(
                            isPlaying: track.isPlaying,
                            tint: tint,
                            trackInfo: track,
                            isCompact: false,
                            isPaused: isEditMode || isDraggingOrResizing
                        )
                    } else {
                        Image(systemName: "airplayaudio")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                    }
                }
            }

            Spacer(minLength: 4)

            // Title & Artist (Native SF Pro)
            VStack(alignment: .leading, spacing: 1.5) {
                if let track {
                    MarqueeText(
                        text: track.title,
                        font: .system(size: 12.5, weight: .semibold),
                        nsFont: .systemFont(ofSize: 12.5, weight: .semibold),
                        containerWidth: max(44.0, tileSize.width - 24.0),
                        isPaused: isDraggingOrResizing
                    )
                    .foregroundColor(.white)

                    Text(track.artist.isEmpty ? track.appName : track.artist)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .lineLimit(1)
                } else {
                    Text("Çalan Yok")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                    Text("Oynatmak için dokun")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                        .lineLimit(1)
                }
            }
            .onTapGesture {
                onExecute()
            }

            Spacer(minLength: 4)

            // Transport Controls
            HStack(spacing: 0) {
                transportButton(systemImage: "backward.fill", iconSize: 13) {
                    mediaObserver.previousTrack()
                }
                Spacer()
                playPauseButton(iconSize: 13.5)
                Spacer()
                transportButton(systemImage: "forward.fill", iconSize: 13) {
                    mediaObserver.nextTrack()
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(12)
    }

    private var w2h1Body: some View {
        HStack(spacing: 8) {
            Button {
                onExecute()
            } label: {
                artworkView(size: 36, cornerRadius: 18)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 1) {
                Text(track?.title ?? "Çalan Yok")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(track?.artist.isEmpty == false ? track!.artist : "Medya")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.54))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            playPauseButton(iconSize: 12.5)
        }
        .padding(.horizontal, 10)
    }

    private var w3h1Body: some View {
        HStack(spacing: 8) {
            Button {
                onExecute()
            } label: {
                artworkView(size: 38, cornerRadius: 19)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 1.5) {
                if let track {
                    MarqueeText(
                        text: track.title,
                        font: .system(size: 11.5, weight: .semibold),
                        nsFont: .systemFont(ofSize: 11.5, weight: .semibold),
                        containerWidth: max(36.0, tileSize.width - 132.0),
                        isPaused: isDraggingOrResizing
                    )
                    .foregroundColor(.white)

                    Text(track.artist.isEmpty ? track.appName : track.artist)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .lineLimit(1)
                } else {
                    Text("Çalan Yok")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.90))
                    Text("Oynatıcıyı aç")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onTapGesture {
                onExecute()
            }

            HStack(spacing: 4) {
                transportButton(systemImage: "backward.fill", iconSize: 12) {
                    mediaObserver.previousTrack()
                }
                playPauseButton(iconSize: 13)
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 10)
    }

    private var landscapeWideBody: some View {
        let artDim: CGFloat = gridSize == .w4h2 ? 84.0 : 68.0
        let rightTextWidth = max(44.0, tileSize.width - artDim - 38.0)

        return HStack(spacing: 12) {
            Button {
                onExecute()
            } label: {
                artworkView(size: artDim, cornerRadius: 12)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if let track {
                        AudioVisualizerView(
                            isPlaying: track.isPlaying,
                            tint: tint,
                            trackInfo: track,
                            isCompact: true,
                            isPaused: isEditMode || isDraggingOrResizing
                        )
                    } else {
                        Image(systemName: "airplayaudio")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    Text(track?.appName.isEmpty == false ? track!.appName : "Medya")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 1.5) {
                    if let track {
                        MarqueeText(
                            text: track.title,
                            font: .system(size: 13, weight: .semibold),
                            nsFont: .systemFont(ofSize: 13, weight: .semibold),
                            containerWidth: rightTextWidth,
                            isPaused: isDraggingOrResizing
                        )
                        .foregroundColor(.white)

                        Text(track.artist.isEmpty ? track.appName : track.artist)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.56))
                            .lineLimit(1)
                    } else {
                        Text("Çalan Yok")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                        Text("Oynatmak için dokun")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                }
                .onTapGesture {
                    onExecute()
                }

                Spacer(minLength: 6)

                HStack(spacing: gridSize == .w4h2 ? 12 : 6) {
                    transportButton(systemImage: "backward.fill", iconSize: 13) {
                        mediaObserver.previousTrack()
                    }
                    playPauseButton(iconSize: 13.5)
                    transportButton(systemImage: "forward.fill", iconSize: 13) {
                        mediaObserver.nextTrack()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
    }

    private var w4h1Body: some View {
        HStack(spacing: 10) {
            Button {
                onExecute()
            } label: {
                artworkView(size: 38, cornerRadius: 19)
            }
            .buttonStyle(ControlTilePressStyle())

            VStack(alignment: .leading, spacing: 1.5) {
                if let track {
                    MarqueeText(
                        text: track.title,
                        font: .system(size: 12, weight: .semibold),
                        nsFont: .systemFont(ofSize: 12, weight: .semibold),
                        containerWidth: max(44.0, tileSize.width - 174.0),
                        isPaused: isDraggingOrResizing
                    )
                    .foregroundColor(.white)

                    Text(track.artist.isEmpty ? track.appName : track.artist)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .lineLimit(1)
                } else {
                    Text("Medya Hazır")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.90))
                    Text("Oynatıcıyı aç")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onTapGesture {
                onExecute()
            }

            HStack(spacing: 8) {
                transportButton(systemImage: "backward.fill", iconSize: 12.5) {
                    mediaObserver.previousTrack()
                }
                playPauseButton(iconSize: 13.5)
                transportButton(systemImage: "forward.fill", iconSize: 12.5) {
                    mediaObserver.nextTrack()
                }
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, 10)
    }

    private func transportButton(systemImage: String, iconSize: CGFloat, action: @escaping () -> Void) -> some View {
        MediaTransportButton(
            systemImage: systemImage,
            iconSize: iconSize,
            isPrimary: false,
            isPlaying: false,
            action: action
        )
    }

    private func playPauseButton(iconSize: CGFloat) -> some View {
        let playing = (track?.isPlaying == true)
        return MediaTransportButton(
            systemImage: playing ? "pause.fill" : "play.fill",
            iconSize: iconSize,
            isPrimary: true,
            isPlaying: playing
        ) {
            mediaObserver.togglePlayPause()
        }
    }
}

struct MediaTransportButton: View {
    let systemImage: String
    let iconSize: CGFloat
    var isPrimary: Bool = false
    var isPlaying: Bool = false
    let action: () -> Void

    @State private var isHovered: Bool = false

    private var frameSize: CGFloat {
        isPrimary ? 28 : 26
    }

    private var backgroundFill: Color {
        if isPrimary {
            return isPlaying
                ? Color.white
                : Color.white.opacity(isHovered ? 0.22 : 0.13)
        }
        return Color.white.opacity(isHovered ? 0.12 : 0.0)
    }

    private var iconForeground: Color {
        if isPrimary {
            return isPlaying ? .black : .white
        }
        return .white.opacity(isHovered ? 1.0 : 0.78)
    }

    private var opticalOffsetX: CGFloat {
        (isPrimary && !isPlaying) ? 1.0 : 0.0
    }

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: isPrimary ? .bold : .semibold))
                .foregroundColor(iconForeground)
                .offset(x: opticalOffsetX)
                .frame(width: frameSize, height: frameSize)
                .background(
                    Circle()
                        .fill(backgroundFill)
                )
        }
        .buttonStyle(ControlTilePressStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .onDisappear {
            isHovered = false
        }
    }
}
