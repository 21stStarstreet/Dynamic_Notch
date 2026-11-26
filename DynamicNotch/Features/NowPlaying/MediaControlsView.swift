// MediaControlsView.swift
// DynamicNotch / Features / NowPlaying
//
// Playback transport buttons (Previous, prominent Play/Pause, Next) with Apple-grade
// hover feedback, strictly centered geometry, and secondary action wings (Favorite, AirPlay, Lyrics).

import SwiftUI

struct MediaControlsView: View {

    let isPlaying: Bool
    let onPrevious: () -> Void
    let onTogglePlayPause: () -> Void
    let onNext: () -> Void
    var onToggleFavorite: (() -> Void)? = nil
    var isFavorited: Bool = false
    var favoriteTint: Color = Color(red: 0.114, green: 0.843, blue: 0.376)
    var onToggleLyrics: (() -> Void)? = nil
    var isLyricsActive: Bool = false
    var onToggleVolume: (() -> Void)? = nil
    var isVolumeActive: Bool = false
    var volumeObserver: VolumeObserver? = nil
    var onToggleAudioRoute: (() -> Void)? = nil
    var isAudioRouteActive: Bool = false
    var lyricsTint: Color = .white

    @State private var hoveredButton: Int? = nil

    var body: some View {
        HStack(alignment: .center) {
            // Left wing: Favorite button
            if let onToggleFavorite {
                favoriteButton(action: onToggleFavorite)
            }

            Spacer()

            // Center: strictly centered playback transport
            HStack(spacing: 10) {
                transportButton(
                    id: 0,
                    systemName: "backward.fill",
                    iconSize: 13,
                    frameSize: 28,
                    action: onPrevious
                )

                mainPlayPauseButton(action: onTogglePlayPause)

                transportButton(
                    id: 2,
                    systemName: "forward.fill",
                    iconSize: 13,
                    frameSize: 28,
                    action: onNext
                )
            }

            Spacer()

            // Right wing: Lyrics, Volume Drawer, & AirPlay Audio Route
            HStack(spacing: 5) {
                if let onToggleLyrics {
                    lyricsButton(action: onToggleLyrics)
                }

                if let onToggleVolume, let volumeObserver {
                    VolumeDrawerToggleButton(
                        volumeObserver: volumeObserver,
                        isActive: isVolumeActive,
                        accentTint: lyricsTint,
                        action: onToggleVolume
                    )
                }

                if let onToggleAudioRoute {
                    audioRouteButton(action: onToggleAudioRoute)
                }
            }
        }
        .frame(height: 36)
    }

    private func mainPlayPauseButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 34, height: 34)
                    .shadow(color: Color.white.opacity(hoveredButton == 1 ? 0.30 : 0.12), radius: 6, x: 0, y: 1)

                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(.black)
                    .offset(x: isPlaying ? 0 : 1.2)
            }
            .scaleEffect(hoveredButton == 1 ? 1.08 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.65), value: hoveredButton)
            .animation(.spring(response: 0.28, dampingFraction: 0.70), value: isPlaying)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredButton = isHovering ? 1 : nil
            if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .help(isPlaying ? "Duraklat" : "Oynat")
    }

    private func favoriteButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: isFavorited ? "heart.fill" : "heart")
                .font(.system(size: 12.0, weight: .semibold))
                .foregroundColor(isFavorited ? favoriteTint : .white.opacity(hoveredButton == 5 ? 1.0 : 0.70))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(isFavorited ? favoriteTint.opacity(0.24) : Color.white.opacity(hoveredButton == 5 ? 0.16 : 0.08))
                )
                .scaleEffect(hoveredButton == 5 ? (isFavorited ? 1.12 : 1.08) : 1.0)
                .animation(.spring(response: 0.28, dampingFraction: 0.65), value: isFavorited)
                .animation(.easeOut(duration: 0.14), value: hoveredButton)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredButton = isHovering ? 5 : nil
            if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .help(isFavorited ? "Favorilerden Çıkar" : "Favorilere Ekle")
    }

    private func audioRouteButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "airplayaudio")
                .font(.system(size: 12.0, weight: .semibold))
                .foregroundColor(isAudioRouteActive ? lyricsTint : .white.opacity(hoveredButton == 4 ? 1.0 : 0.70))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(isAudioRouteActive ? lyricsTint.opacity(0.24) : Color.white.opacity(hoveredButton == 4 ? 0.16 : 0.08))
                )
                .scaleEffect(hoveredButton == 4 ? 1.08 : 1.0)
                .animation(.easeOut(duration: 0.14), value: hoveredButton)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredButton = isHovering ? 4 : nil
            if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .help("Ses Çıkış Cihazları")
    }

    private func lyricsButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: isLyricsActive ? "quote.bubble.fill" : "quote.bubble")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(isLyricsActive ? lyricsTint : .white.opacity(hoveredButton == 3 ? 1.0 : 0.70))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(isLyricsActive ? lyricsTint.opacity(0.24) : Color.white.opacity(hoveredButton == 3 ? 0.16 : 0.08))
                )
                .scaleEffect(hoveredButton == 3 ? 1.08 : 1.0)
                .animation(.easeOut(duration: 0.14), value: hoveredButton)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredButton = isHovering ? 3 : nil
            if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .help("Şarkı Sözleri")
    }

    private func transportButton(
        id: Int,
        systemName: String,
        iconSize: CGFloat,
        frameSize: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(.white.opacity(hoveredButton == id ? 1.0 : 0.85))
                .frame(width: frameSize, height: frameSize)
                .background(
                    Circle()
                        .fill(Color.white.opacity(hoveredButton == id ? 0.18 : 0.08))
                )
                .scaleEffect(hoveredButton == id ? 1.10 : 1.0)
                .animation(.spring(response: 0.24, dampingFraction: 0.65), value: hoveredButton)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredButton = isHovering ? id : nil
            if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .help(id == 0 ? "Önceki Parça" : "Sonraki Parça")
    }
}

private struct VolumeDrawerToggleButton: View {
    @ObservedObject var volumeObserver: VolumeObserver
    let isActive: Bool
    let accentTint: Color
    let action: () -> Void

    @State private var isHovered: Bool = false

    private var isEffectiveMuted: Bool {
        volumeObserver.isMuted || volumeObserver.volume <= 0.005
    }

    private var iconName: String {
        if isEffectiveMuted { return "speaker.slash.fill" }
        if volumeObserver.volume < 0.33 { return "speaker.wave.1.fill" }
        if volumeObserver.volume < 0.66 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private var iconColor: Color {
        if isActive { return accentTint }
        if isEffectiveMuted { return .notchRed }
        return .white.opacity(isHovered ? 1.0 : 0.70)
    }

    private var circleFill: Color {
        if isActive { return accentTint.opacity(0.24) }
        if isEffectiveMuted { return Color.notchRed.opacity(isHovered ? 0.24 : 0.14) }
        return Color.white.opacity(isHovered ? 0.16 : 0.08)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: iconName)
                .font(.system(size: 12.0, weight: .semibold))
                .foregroundColor(iconColor)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(circleFill)
                )
                .scaleEffect(isHovered ? 1.08 : 1.0)
                .animation(.easeOut(duration: 0.14), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .onDisappear {
            isHovered = false
        }
        .help("Ses Düzeyi")
    }
}
