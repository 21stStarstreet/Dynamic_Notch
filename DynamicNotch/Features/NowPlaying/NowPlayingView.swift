// NowPlayingView.swift
// DynamicNotch / Features / NowPlaying
//
// Primary media player LiveActivity view inside the expanded notch.
//
// Landscape 3:2 Ratio Layout Architecture
// ────────────────────────────────────────
// • 2-Column Balanced Design:
//   - Column 1 (Left): 68×68 Album Artwork with ambient bloom glow.
//   - Column 2 (Right):
//       - Row 1: Track Title, Artist, source tag, and live 4-bar Audio Visualizer.
//       - Row 2: Full-width lengthened interactive scrubber with timestamps.
//       - Row 3: Centered primary transport controls (Play/Pause CTA) and utility wings.
// • Collapsible Drawers: Synchronized Lyrics and Audio Route Switcher.

import SwiftUI

struct NowPlayingView: View {

    let info: NowPlayingInfo
    let observer: MediaObserver
    let volumeObserver: VolumeObserver

    @ObservedObject private var viewModel = NowPlayingViewModel.shared
    @State private var isDraggingScrubber = false
    @State private var scrubbedTime: TimeInterval = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Main Landscape Card Body (2-Column Architecture)
            HStack(alignment: .center, spacing: 14) {

                // Column 1 (Left): 68×68 Album Artwork with Ambient Glow
                ZStack {
                    NowPlayingAmbientGlowView(
                        artwork: info.artwork,
                        isPlaying: info.isPlaying
                    )
                    .equatable()

                    AlbumArtView(
                        image: info.artwork,
                        isPlaying: info.isPlaying,
                        size: 68,
                        cornerRadius: 15
                    )
                }
                .contentShape(RoundedRectangle(cornerRadius: 15))
                .onTapGesture {
                    openMusicApp()
                }
                .onHover { inside in
                    let targetCursor: NSCursor = inside ? .pointingHand : .arrow
                    if NSCursor.current != targetCursor { targetCursor.set() }
                }

                // Column 2 (Right): Track Details, Scrubber & Controls
                VStack(alignment: .leading, spacing: 5) {

                    // Row 1: Title, Artist, & Live Visualizer
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .center, spacing: 6) {
                                Text(info.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                AudioVisualizerView(
                                    isPlaying: info.isPlaying,
                                    tint: viewModel.accentColor,
                                    trackInfo: info,
                                    isCompact: false
                                )
                            }

                            HStack(spacing: 4) {
                                Text(info.artist.isEmpty ? "Bilinmeyen Sanatçı" : info.artist)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.68))
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                if !info.album.isEmpty {
                                    Text("•")
                                        .font(.system(size: 10))
                                        .foregroundColor(.white.opacity(0.30))

                                    Text(info.album)
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(.white.opacity(0.40))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            openMusicApp()
                        }
                        .onHover { inside in
                            let targetCursor: NSCursor = inside ? .pointingHand : .arrow
                            if NSCursor.current != targetCursor { targetCursor.set() }
                        }
                    }

                    // Row 2: Lengthened Full-Width Scrubber
                    InteractiveScrubberView(
                        currentTime: isDraggingScrubber ? scrubbedTime : viewModel.liveElapsedTime,
                        duration: info.duration,
                        tint: viewModel.accentColor,
                        onScrubStart: {
                            isDraggingScrubber = true
                            scrubbedTime = viewModel.liveElapsedTime
                        },
                        onScrubChanged: { newTime in
                            scrubbedTime = newTime
                        },
                        onScrubEnd: { finalTime in
                            isDraggingScrubber = false
                            viewModel.liveElapsedTime = finalTime
                            observer.seek(to: finalTime)
                        }
                    )

                    // Row 3: Elevated Transport Controls & Action Buttons
                    MediaControlsView(
                        isPlaying: info.isPlaying,
                        onPrevious: { observer.previousTrack() },
                        onTogglePlayPause: { observer.togglePlayPause() },
                        onNext: { observer.nextTrack() },
                        onToggleFavorite: { observer.toggleFavorite(for: info) },
                        isFavorited: viewModel.isFavorited,
                        favoriteTint: favoriteTint,
                        onToggleLyrics: { viewModel.toggleLyrics() },
                        isLyricsActive: viewModel.isLyricsExpanded,
                        onToggleVolume: { viewModel.toggleVolume() },
                        isVolumeActive: viewModel.isVolumeExpanded,
                        volumeObserver: volumeObserver,
                        onToggleAudioRoute: { viewModel.toggleAudioRoute() },
                        isAudioRouteActive: viewModel.isAudioRouteExpanded,
                        lyricsTint: viewModel.accentColor
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Drawers (Lyrics / Volume / Audio Route)
            if viewModel.isLyricsExpanded {
                VStack(spacing: 8) {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 0.75)
                        .padding(.horizontal, 2)
                        .padding(.top, 4)

                    SynchronizedLyricsView(
                        lyricsState: viewModel.lyricsState,
                        viewModel: viewModel,
                        accentColor: viewModel.accentColor,
                        observer: observer
                    )
                }
                .transition(.opacity)
            } else if viewModel.isVolumeExpanded {
                VStack(spacing: 8) {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 0.75)
                        .padding(.horizontal, 2)
                        .padding(.top, 4)

                    NowPlayingVolumeDrawerView(
                        volumeObserver: volumeObserver,
                        accentColor: viewModel.accentColor
                    )
                }
                .transition(.opacity)
            } else if viewModel.isAudioRouteExpanded {
                VStack(spacing: 8) {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 0.75)
                        .padding(.horizontal, 2)
                        .padding(.top, 4)

                    AudioRoutePickerView(accentColor: viewModel.accentColor)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
        )
        .onAppear {
            viewModel.sync(with: info)
        }
        .onChange(of: info) { _, newInfo in
            viewModel.sync(with: newInfo)
        }
        .onDisappear {
            viewModel.pauseTickTimer()
        }
    }

    private func openMusicApp() {
        observer.openActiveMediaApp(for: info)
    }

    private var favoriteTint: Color {
        let app = info.appName.lowercased()
        if app.contains("spotify") {
            return Color(red: 0.114, green: 0.843, blue: 0.376)
        } else if app.contains("music") {
            return Color(red: 0.98, green: 0.22, blue: 0.38)
        } else {
            return viewModel.accentColor
        }
    }
}

// MARK: - Apple-Grade Interactive Scrubber Component

struct InteractiveScrubberView: View {

    let currentTime: TimeInterval
    let duration: TimeInterval
    var tint: Color = .white
    let onScrubStart: () -> Void
    let onScrubChanged: (TimeInterval) -> Void
    let onScrubEnd: (TimeInterval) -> Void

    @State private var isHovering: Bool = false
    @State private var isDragging: Bool = false

    private var effectiveDuration: TimeInterval {
        max(duration, 0)
    }

    private var progressFraction: Double {
        guard effectiveDuration > 0 else { return 0 }
        return min(max(currentTime / effectiveDuration, 0.0), 1.0)
    }

    private var remainingTime: TimeInterval {
        max(0, effectiveDuration - currentTime)
    }

    var body: some View {
        HStack(spacing: 8) {
            // Left: Elapsed Time (Monospaced with dynamic brightness)
            Text(currentTime.formattedMinutesSeconds)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundColor(.white.opacity(isDragging ? 0.95 : (isHovering ? 0.82 : 0.50)))
                .frame(minWidth: 28, alignment: .leading)
                .animation(.easeOut(duration: 0.16), value: isDragging || isHovering)

            // Center: Apple Signature Interactive Scrubber Track
            LiquidGlassTrackBar(
                progressFraction: progressFraction,
                tint: tint,
                isHovering: isHovering,
                isDragging: isDragging,
                onDragChanged: { fraction in
                    guard effectiveDuration > 0 else { return }
                    if !isDragging {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            isDragging = true
                        }
                        NotchViewModel.shared?.beginControlInteraction()
                        onScrubStart()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    }
                    onScrubChanged(fraction * effectiveDuration)
                },
                onDragEnded: { fraction in
                    guard effectiveDuration > 0 else { return }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        isDragging = false
                    }
                    onScrubEnd(fraction * effectiveDuration)
                    NotchViewModel.shared?.endControlInteraction()
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                }
            )
            .frame(height: 18)
            .onHover { hovering in
                withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                    isHovering = hovering
                }
                NotchViewModel.shared?.isHoveringSlider = hovering
                LiquidGlassSliderCursor.setPointingHand(hovering)
            }

            // Right: Remaining Time (Monospaced with dynamic brightness)
            Group {
                if effectiveDuration > 0 {
                    Text("-\(remainingTime.formattedMinutesSeconds)")
                } else {
                    Text("--:--")
                }
            }
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundColor(.white.opacity(isDragging ? 0.95 : (isHovering ? 0.82 : 0.50)))
            .frame(minWidth: 32, alignment: .trailing)
            .animation(.easeOut(duration: 0.16), value: isDragging || isHovering)
        }
        .onDisappear {
            if isDragging {
                NotchViewModel.shared?.endControlInteraction()
            }
            isHovering = false
            isDragging = false
            NotchViewModel.shared?.isHoveringSlider = false
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }
}

// MARK: - Ambient Artwork Glow

private struct NowPlayingAmbientGlowView: View, Equatable {
    let artwork: NSImage?
    let isPlaying: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.artwork === rhs.artwork && lhs.isPlaying == rhs.isPlaying
    }

    var body: some View {
        if let art = artwork {
            Image(nsImage: art)
                .resizable()
                .scaledToFill()
                .frame(width: 68, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .blur(radius: 10)
                .opacity(isPlaying ? 0.32 : 0.12)
                .scaleEffect(isPlaying ? 1.04 : 0.96)
        }
    }
}

// MARK: - Inline Volume Control Drawer (Underneath NowPlayingView)

private struct NowPlayingVolumeDrawerView: View {
    @ObservedObject var volumeObserver: VolumeObserver
    var accentColor: Color

    @State private var isHoveringMute: Bool = false
    @State private var isHoveringSlider: Bool = false
    @State private var isDraggingSlider: Bool = false
    @State private var localScrubValue: Float? = nil
    @State private var hitEdgeHaptic: Bool = false

    private var effectiveVolume: Float {
        if let localScrubValue {
            return min(max(localScrubValue, 0.0), 1.0)
        }
        return volumeObserver.isMuted ? 0.0 : min(max(volumeObserver.volume, 0.0), 1.0)
    }

    private var isEffectiveMuted: Bool {
        effectiveVolume <= 0.005 || (localScrubValue == nil && volumeObserver.isMuted)
    }

    private var numericLevel: Int {
        Int(round(effectiveVolume * 100))
    }

    private var speakerIcon: String {
        if isEffectiveMuted { return "speaker.slash.fill" }
        if effectiveVolume < 0.33 { return "speaker.wave.1.fill" }
        if effectiveVolume < 0.66 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private var activeTint: Color {
        isEffectiveMuted ? .notchRed : accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header row matching AudioRoutePickerView aesthetic
            HStack(spacing: 6) {
                Image(systemName: speakerIcon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(activeTint)
                    .contentTransition(.symbolEffect(.replace))

                Text("SES DÜZEYİ")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.45))
                    .tracking(0.6)

                Spacer(minLength: 6)

                Text(volumeObserver.outputDeviceName.isEmpty ? "Mac Hoparlörleri" : volumeObserver.outputDeviceName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 4)

            // Controls row: Mute Toggle + Liquid Glass Scrubber + Numeric Percentage
            HStack(spacing: 10) {
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    NotchViewModel.shared?.markNowPlayingVolumeInteraction()
                    volumeObserver.toggleMute()
                    NotchViewModel.shared?.endNowPlayingVolumeInteraction(delay: 0.35)
                } label: {
                    Image(systemName: speakerIcon)
                        .font(.system(size: 12.0, weight: .semibold))
                        .foregroundColor(isEffectiveMuted ? .notchRed : .white.opacity(isHoveringMute ? 1.0 : 0.85))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(isEffectiveMuted
                                    ? Color.notchRed.opacity(isHoveringMute ? 0.24 : 0.16)
                                    : Color.white.opacity(isHoveringMute ? 0.16 : 0.08))
                        )
                        .scaleEffect(isHoveringMute ? 1.08 : 1.0)
                        .animation(.easeOut(duration: 0.14), value: isHoveringMute)
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    isHoveringMute = hovering
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }
                .help(isEffectiveMuted ? "Sesi Aç" : "Sessize Al")

                LiquidGlassTrackBar(
                    progressFraction: Double(effectiveVolume),
                    tint: activeTint,
                    isHovering: isHoveringSlider,
                    isDragging: isDraggingSlider,
                    theme: .darkNotch,
                    metrics: .standard,
                    troughColorOverride: isEffectiveMuted ? Color.notchRed.opacity(0.20) : nil,
                    onDragChanged: { fraction in
                        if !isDraggingSlider {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                isDraggingSlider = true
                            }
                            NotchViewModel.shared?.markNowPlayingVolumeInteraction()
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        }
                        if fraction <= 0.001 || fraction >= 0.999 {
                            if !hitEdgeHaptic {
                                hitEdgeHaptic = true
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            }
                        } else {
                            hitEdgeHaptic = false
                        }
                        let clamped = Float(fraction)
                        localScrubValue = clamped
                        volumeObserver.setVolume(clamped)
                    },
                    onDragEnded: { fraction in
                        let clamped = Float(fraction)
                        volumeObserver.setVolume(clamped)
                        localScrubValue = nil
                        hitEdgeHaptic = false
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            isDraggingSlider = false
                        }
                        NotchViewModel.shared?.endNowPlayingVolumeInteraction(delay: 0.35)
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    }
                )
                .frame(height: 18)
                .onHover { hovering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                        isHoveringSlider = hovering
                    }
                    NotchViewModel.shared?.isHoveringSlider = hovering
                    LiquidGlassSliderCursor.setPointingHand(hovering)
                }

                Text("%\(numericLevel)")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(isEffectiveMuted ? .notchRed : .white.opacity(isDraggingSlider ? 0.95 : (isHoveringSlider ? 0.82 : 0.58)))
                    .frame(minWidth: 34, alignment: .trailing)
                    .animation(.easeOut(duration: 0.16), value: isDraggingSlider || isHoveringSlider)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
        }
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDisappear {
            if isDraggingSlider {
                NotchViewModel.shared?.endNowPlayingVolumeInteraction(delay: 0.35)
            }
            isHoveringMute = false
            isHoveringSlider = false
            isDraggingSlider = false
            localScrubValue = nil
            hitEdgeHaptic = false
            NotchViewModel.shared?.isHoveringSlider = false
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }
}
