//
//  ControlCenterCatalogCards.swift
//  DynamicNotch
//
//  Gallery card shell, status badges, mini widget previews, and action icon tiles for the Control Center catalog.
//

import SwiftUI
import AppKit

// MARK: - Shared Catalog Card Container, Badges & Mini Previews

struct CatalogCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct CatalogPlacedBadge: View {
    let placedCount: Int
    var showVerboseLabel: Bool = false

    var body: some View {
        if showVerboseLabel && placedCount > 0 {
            Text(placedCount > 1 ? "×\(placedCount) Eklendi" : "Eklendi")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.76))
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.10))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                        )
                )
        } else if placedCount > 1 {
            Text("×\(placedCount)")
                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.86))
                .padding(.horizontal, 5)
                .frame(height: 16)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.14))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                        )
                )
        } else if placedCount == 1 {
            Image(systemName: "checkmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(.white.opacity(0.84))
                .frame(width: 16, height: 16)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.14))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                        )
                )
        }
    }
}

struct MiniConnectivityOrb: View {
    let symbol: String
    let color: Color
    let diameter: CGFloat
    let iconSize: CGFloat
    let useBlackIconBackgrounds: Bool

    var body: some View {
        Circle()
            .fill(useBlackIconBackgrounds ? Color.black : color)
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            )
            .frame(width: diameter, height: diameter)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundColor(.white)
            )
    }
}

struct MiniBatteryRing: View {
    let accentColor: Color
    let diameter: CGFloat
    let strokeWidth: CGFloat
    let boltSize: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.14), lineWidth: strokeWidth)
            Circle()
                .trim(from: 0, to: 0.78)
                .stroke(accentColor, style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "bolt.fill")
                .font(.system(size: boltSize, weight: .bold))
                .foregroundColor(accentColor)
        }
        .frame(width: diameter, height: diameter)
    }
}

struct MiniLiquidGlassScrubber: View {
    let tint: Color
    var axis: LiquidGlassSliderAxis = .horizontal
    var trackLength: CGFloat = 72
    var fraction: CGFloat = 0.68

    var body: some View {
        let clamped = min(max(fraction, 0.0), 1.0)
        if axis == .horizontal {
            let filled = trackLength * clamped
            let thumbW: CGFloat = 13
            let thumbOffset = max(0, min(trackLength - thumbW, filled - (thumbW / 2.0)))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.16))
                    .frame(width: trackLength, height: 3.5)

                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: max(3.5, thumbOffset + thumbW * 0.5), height: 3.5)

                miniThumb(width: thumbW, height: 9, startPoint: .leading, endPoint: .trailing)
                    .offset(x: thumbOffset)
            }
            .frame(width: trackLength, height: 11, alignment: .leading)
        } else {
            let filled = trackLength * clamped
            let thumbH: CGFloat = 13
            let thumbOffset = max(0, min(trackLength - thumbH, filled - (thumbH / 2.0)))

            ZStack(alignment: .bottom) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 3.5, height: trackLength)

                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: 3.5, height: max(3.5, thumbOffset + thumbH * 0.5))

                miniThumb(width: 9, height: thumbH, startPoint: .bottom, endPoint: .top)
                    .offset(y: -thumbOffset)
            }
            .frame(width: 11, height: trackLength, alignment: .bottom)
        }
    }

    private func miniThumb(width: CGFloat, height: CGFloat, startPoint: UnitPoint, endPoint: UnitPoint) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(red: 0.11, green: 0.11, blue: 0.12).opacity(0.95))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.36), Color.white.opacity(0.24)],
                            startPoint: startPoint,
                            endPoint: endPoint
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.68), lineWidth: 0.6)
            )
            .frame(width: width, height: height)
    }
}

struct CatalogGalleryCardShell<Content: View>: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let onInspect: () -> Void
    let onQuickAdd: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var isHovered: Bool = false

    private var surfaceFill: Color {
        isHovered
            ? Color(red: 0.149, green: 0.149, blue: 0.165) // #26262A
            : Color(red: 0.114, green: 0.114, blue: 0.125) // #1D1D20
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            onInspect()
        } label: {
            ZStack(alignment: .topTrailing) {
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                statusBadge
                    .padding(7)
            }
            .frame(height: 74)
            .frame(maxWidth: .infinity)
            .background(
                shape
                    .fill(surfaceFill)
                    .overlay(
                        shape
                            .strokeBorder(Color.white.opacity(isHovered ? 0.16 : 0.08), lineWidth: 0.5)
                    )
            )
            .contentShape(shape)
        }
        .buttonStyle(CatalogCardPressStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            isHovered = false
        }
        .contextMenu {
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                onQuickAdd()
            } label: {
                Label("Hızlı Ekle (\(kind.defaultSize.displayLabel))", systemImage: "plus.circle")
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if isHovered {
            Image(systemName: "chevron.right")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(.white.opacity(0.88))
                .frame(width: 18, height: 18)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                )
                .transition(.scale(scale: 0.8).combined(with: .opacity))
        } else {
            CatalogPlacedBadge(placedCount: placedCount)
        }
    }
}

// MARK: - Rich Visual Widget Preview Card

struct CatalogRichWidgetCard: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let useBlackIconBackgrounds: Bool
    let onInspect: () -> Void
    let onQuickAdd: () -> Void

    var body: some View {
        CatalogGalleryCardShell(
            kind: kind,
            placedCount: placedCount,
            onInspect: onInspect,
            onQuickAdd: onQuickAdd
        ) {
            VStack(spacing: 6) {
                Spacer(minLength: 2)

                miniPreview
                    .frame(height: 32)

                Text(kind.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var miniPreview: some View {
        switch kind {
        case .mediaPlayer:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
                    .frame(width: 28, height: 28)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.76))
                        .frame(width: 46, height: 3.5)

                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.30))
                        .frame(width: 30, height: 2.5)

                    HStack(spacing: 7) {
                        Image(systemName: "backward.fill")
                        Image(systemName: "play.fill")
                        Image(systemName: "forward.fill")
                    }
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.84))
                }
            }

        case .connectivityCluster:
            HStack(spacing: 7) {
                MiniConnectivityOrb(symbol: "wifi", color: Color(red: 0.00, green: 0.48, blue: 1.00), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
                MiniConnectivityOrb(symbol: "personalhotspot", color: Color(red: 0.20, green: 0.78, blue: 0.35), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
                MiniConnectivityOrb(symbol: "dot.radiowaves.left.and.right", color: Color(red: 0.00, green: 0.48, blue: 1.00), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
                MiniConnectivityOrb(symbol: "moon.fill", color: Color(red: 0.35, green: 0.34, blue: 0.84), diameter: 22, iconSize: 9.5, useBlackIconBackgrounds: useBlackIconBackgrounds)
            }

        case .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider:
            HStack(spacing: 7) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(kind.accentColor)
                    .frame(width: 16, alignment: .center)

                MiniLiquidGlassScrubber(tint: kind.accentColor, axis: .horizontal, trackLength: 72)
            }

        case .batteryStatus:
            HStack(spacing: 7) {
                MiniBatteryRing(accentColor: kind.accentColor, diameter: 26, strokeWidth: 2.5, boltSize: 9.5)

                Text("%78")
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
            }

        default:
            Image(systemName: kind.systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

// MARK: - Clean 3-Column Quick Action Icon Tile

struct CatalogActionIconTile: View {
    let kind: ControlModuleKind
    let placedCount: Int
    let useBlackIconBackgrounds: Bool
    let onInspect: () -> Void
    let onQuickAdd: () -> Void

    var body: some View {
        CatalogGalleryCardShell(
            kind: kind,
            placedCount: placedCount,
            onInspect: onInspect,
            onQuickAdd: onQuickAdd
        ) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 34, height: 34)

                    Image(systemName: kind.systemImage)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(kind.title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
        }
    }
}

