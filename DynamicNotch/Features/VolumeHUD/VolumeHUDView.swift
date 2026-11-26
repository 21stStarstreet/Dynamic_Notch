// VolumeHUDView.swift
// DynamicNotch / Features / VolumeHUD
//
// Apple-grade Volume HUD with interactive volume scrub bar,
// mute toggle, and horizontal expanding audio route switcher drawer
// featuring both Output and Input (Microphone) controls when expanded.

import SwiftUI
import AppKit

struct VolumeHUDView: View {

    let volume: Float
    var isMuted: Bool = false
    var deviceName: String = VolumeObserver.currentOutputDeviceName
    var onToggleMute: (() -> Void)? = nil
    var onSetVolume: ((Float) -> Void)? = nil

    @ObservedObject private var hudVM = VolumeHUDViewModel.shared
    @ObservedObject private var audioManager = AudioDeviceManager.shared

    @State private var isDraggingBar: Bool = false
    @State private var isHoveringBar: Bool = false
    @State private var localScrubVolume: Float? = nil
    @State private var hitOutputEdgeHaptic: Bool = false
    @State private var isHoveringMuteButton: Bool = false
    @State private var isHoveringRouteButton: Bool = false

    @State private var isDraggingInputBar: Bool = false
    @State private var isHoveringInputBar: Bool = false
    @State private var localInputScrubVolume: Float? = nil
    @State private var hitInputEdgeHaptic: Bool = false
    @State private var isHoveringInputMuteButton: Bool = false

    private var effectiveOutputVolume: Float {
        if let localScrubVolume {
            return min(max(localScrubVolume, 0.0), 1.0)
        }
        return isMuted ? 0.0 : min(max(volume, 0.0), 1.0)
    }

    private var isEffectiveMuted: Bool {
        effectiveOutputVolume <= 0.005 || (localScrubVolume == nil && isMuted)
    }

    private var numericLevel: Int {
        isEffectiveMuted ? 0 : Int(round(effectiveOutputVolume * 100))
    }

    private var displayDeviceName: String {
        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Mac Hoparlörleri" : trimmed
    }

    private var displayInputDeviceName: String {
        let name = audioManager.currentDefaultInputDevice?.name ?? "Dahili Mikrofon"
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Dahili Mikrofon" : trimmed
    }

    private var effectiveInputVolume: Float {
        if let localInputScrubVolume {
            return min(max(localInputScrubVolume, 0.0), 1.0)
        }
        return audioManager.isInputMuted ? 0.0 : min(max(audioManager.inputVolume, 0.0), 1.0)
    }

    private var isEffectiveInputMuted: Bool {
        effectiveInputVolume <= 0.005 || (localInputScrubVolume == nil && audioManager.isInputMuted)
    }

    private var numericInputLevel: Int {
        isEffectiveInputMuted ? 0 : Int(round(effectiveInputVolume * 100))
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            // Left Pane: Persistent volume controls + Input volume controls when expanded
            volumeControlsView
                .frame(width: hudVM.isAudioRouteExpanded ? 230 : nil)

            // Right Pane: Exact AudioRoutePickerView as in Now Playing (slides in horizontally)
            if hudVM.isAudioRouteExpanded {
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 0.75)
                    .padding(.horizontal, 14)
                    .transition(.opacity)

                AudioRoutePickerView(accentColor: Color(red: 0.20, green: 0.60, blue: 1.0))
                    .frame(width: 250)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .trailing)),
                        removal: .opacity
                    ))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDisappear {
            if isDraggingBar || isDraggingInputBar {
                NotchViewModel.shared?.endControlInteraction()
            }
            isDraggingBar = false
            isHoveringBar = false
            localScrubVolume = nil
            hitOutputEdgeHaptic = false
            isHoveringMuteButton = false
            isDraggingInputBar = false
            isHoveringInputBar = false
            localInputScrubVolume = nil
            hitInputEdgeHaptic = false
            isHoveringInputMuteButton = false
            NotchViewModel.shared?.isHoveringSlider = false
            LiquidGlassSliderCursor.resetIfPointingHand()
        }
    }

    private var volumeControlsView: some View {
        VStack(alignment: .leading, spacing: hudVM.isAudioRouteExpanded ? 6 : 9) {
            // MARK: - Output Section
            VStack(alignment: .leading, spacing: 6) {
                // Top Row: Active Output Device Name + Audio Route Button
                HStack(alignment: .center, spacing: 6) {
                    Text(isEffectiveMuted ? "Sessize Alındı" : displayDeviceName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.notchTitle)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if isEffectiveMuted {
                        Text(displayDeviceName)
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundColor(.notchSubtitle)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    audioRouteButton
                }

                // Output Row: Speaker Icon + Liquid Glass Scrubber Bar + Numeric Level
                HStack(alignment: .center, spacing: 10) {
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        onToggleMute?()
                    } label: {
                        Image(systemName: volumeIcon)
                            .font(.system(size: 15.0, weight: .semibold))
                            .foregroundColor(isEffectiveMuted ? .notchRed : .white.opacity(isHoveringMuteButton ? 1.0 : 0.90))
                            .frame(width: 22, alignment: .leading)
                            .scaleEffect(isHoveringMuteButton ? 1.08 : 1.0)
                            .animation(.easeOut(duration: 0.14), value: isHoveringMuteButton)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        isHoveringMuteButton = hovering
                        LiquidGlassSliderCursor.setPointingHand(hovering)
                    }

                    LiquidGlassTrackBar(
                        progressFraction: Double(effectiveOutputVolume),
                        tint: isEffectiveMuted ? .notchRed : .white,
                        isHovering: isHoveringBar,
                        isDragging: isDraggingBar,
                        theme: .darkNotch,
                        metrics: .standard,
                        troughColorOverride: isEffectiveMuted ? Color.notchRed.opacity(0.22) : nil,
                        onDragChanged: { fraction in
                            if !isDraggingBar {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                    isDraggingBar = true
                                }
                                NotchViewModel.shared?.beginControlInteraction()
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            }
                            if fraction <= 0.001 || fraction >= 0.999 {
                                if !hitOutputEdgeHaptic {
                                    hitOutputEdgeHaptic = true
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                }
                            } else {
                                hitOutputEdgeHaptic = false
                            }
                            let clamped = Float(fraction)
                            localScrubVolume = clamped
                            onSetVolume?(clamped)
                        },
                        onDragEnded: { fraction in
                            let clamped = Float(fraction)
                            onSetVolume?(clamped)
                            localScrubVolume = nil
                            hitOutputEdgeHaptic = false
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                isDraggingBar = false
                            }
                            NotchViewModel.shared?.endControlInteraction()
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        }
                    )
                    .frame(height: 18)
                    .onHover { hovering in
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                            isHoveringBar = hovering
                        }
                        NotchViewModel.shared?.isHoveringSlider = hovering
                        LiquidGlassSliderCursor.setPointingHand(hovering)
                    }

                    Text("\(numericLevel)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(isEffectiveMuted ? .notchRed : .white.opacity(isDraggingBar ? 0.95 : (isHoveringBar ? 0.82 : 0.58)))
                        .frame(width: 28, alignment: .trailing)
                        .animation(.easeOut(duration: 0.16), value: isDraggingBar || isHoveringBar)
                        .contentTransition(.numericText())
                }
            }

            // MARK: - Input Section (Microphone Volume Control when Route Drawer is open)
            if hudVM.isAudioRouteExpanded {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 0.75)
                    .padding(.vertical, 2)
                    .transition(.opacity)

                VStack(alignment: .leading, spacing: 6) {
                    // Input Header Row: Device Name + Mic Indicator
                    HStack(alignment: .center, spacing: 6) {
                        Text(isEffectiveInputMuted ? "Mikrofon Sessizde" : displayInputDeviceName)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.notchTitle)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 4)

                        Text("GİRİŞ")
                            .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                            .foregroundColor(Color.white.opacity(0.70))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(Color.white.opacity(0.12))
                            )
                    }

                    // Input Slider Row: Mic Icon + Liquid Glass Input Scrubber + Numeric Level
                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            audioManager.toggleInputMute()
                        } label: {
                            Image(systemName: isEffectiveInputMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 14.0, weight: .semibold))
                                .foregroundColor(isEffectiveInputMuted ? .notchRed : .white.opacity(isHoveringInputMuteButton ? 1.0 : 0.90))
                                .frame(width: 22, alignment: .leading)
                                .scaleEffect(isHoveringInputMuteButton ? 1.08 : 1.0)
                                .animation(.easeOut(duration: 0.14), value: isHoveringInputMuteButton)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            isHoveringInputMuteButton = hovering
                            LiquidGlassSliderCursor.setPointingHand(hovering)
                        }

                        LiquidGlassTrackBar(
                            progressFraction: Double(effectiveInputVolume),
                            tint: isEffectiveInputMuted ? .notchRed : .white,
                            isHovering: isHoveringInputBar,
                            isDragging: isDraggingInputBar,
                            theme: .darkNotch,
                            metrics: .standard,
                            troughColorOverride: isEffectiveInputMuted ? Color.notchRed.opacity(0.22) : nil,
                            onDragChanged: { fraction in
                                if !isDraggingInputBar {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                        isDraggingInputBar = true
                                    }
                                    NotchViewModel.shared?.beginControlInteraction()
                                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                }
                                if fraction <= 0.001 || fraction >= 0.999 {
                                    if !hitInputEdgeHaptic {
                                        hitInputEdgeHaptic = true
                                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                    }
                                } else {
                                    hitInputEdgeHaptic = false
                                }
                                let clamped = Float(fraction)
                                localInputScrubVolume = clamped
                                audioManager.setDefaultInputVolume(clamped)
                            },
                            onDragEnded: { fraction in
                                let clamped = Float(fraction)
                                audioManager.setDefaultInputVolume(clamped)
                                localInputScrubVolume = nil
                                hitInputEdgeHaptic = false
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                    isDraggingInputBar = false
                                }
                                NotchViewModel.shared?.endControlInteraction()
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                            }
                        )
                        .frame(height: 18)
                        .onHover { hovering in
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                                isHoveringInputBar = hovering
                            }
                            NotchViewModel.shared?.isHoveringSlider = hovering
                            LiquidGlassSliderCursor.setPointingHand(hovering)
                        }

                        Text("\(numericInputLevel)")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(isEffectiveInputMuted ? .notchRed : .white.opacity(isDraggingInputBar ? 0.95 : (isHoveringInputBar ? 0.82 : 0.58)))
                            .frame(width: 28, alignment: .trailing)
                            .animation(.easeOut(duration: 0.16), value: isDraggingInputBar || isHoveringInputBar)
                            .contentTransition(.numericText())
                    }
                }
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.98, anchor: .top)),
                    removal: .opacity
                ))
            }
        }
    }

    private var audioRouteButton: some View {
        Button {
            hudVM.toggleAudioRoute()
        } label: {
            Image(systemName: "airplayaudio")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(hudVM.isAudioRouteExpanded ? Color(red: 0.20, green: 0.60, blue: 1.0) : .white.opacity(isHoveringRouteButton ? 1.0 : 0.65))
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(hudVM.isAudioRouteExpanded ? Color(red: 0.20, green: 0.60, blue: 1.0).opacity(0.22) : Color.white.opacity(isHoveringRouteButton ? 0.16 : 0.06))
                )
                .scaleEffect(isHoveringRouteButton ? 1.08 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHoveringRouteButton = isHovering
            }
        }
    }

    private var volumeIcon: String {
        if isEffectiveMuted { return "speaker.slash.fill" }
        if effectiveOutputVolume < 0.33 { return "speaker.wave.1.fill" }
        if effectiveOutputVolume < 0.66 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}
