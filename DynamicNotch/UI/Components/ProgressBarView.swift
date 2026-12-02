// ProgressBarView.swift
// DynamicNotch / UI / Components
//
// GPU-accelerated progress bar rendered via SwiftUI Canvas.
//
// Why Canvas instead of GeometryReader?
// ─────────────────────────────────────
// Using `GeometryReader` inside a container that is animating its size causes
// SwiftUI to re-evaluate child layout constraints on every frame, which can
// trigger `-layoutSubtreeIfNeeded` or `Update Constraints in Window` exceptions
// in AppKit's NSHostingView. `Canvas` renders directly during the draw pass
// with zero layout invalidation.

import SwiftUI
import AppKit

struct ProgressBarView: View {

    let progress: Double
    var tint: Color = .white
    var backgroundColor: Color = .white.opacity(0.18)
    var isIndeterminate: Bool = false
    var isPaused: Bool = false

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible

    private var clampedProgress: CGFloat {
        CGFloat(min(max(progress, 0.0), 1.0))
    }

    var body: some View {
        if isIndeterminate {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: isPaused || !isNotchContentVisible)) { timeline in
                Canvas { context, size in
                    let radius = size.height / 2.0
                    let bgRect = CGRect(origin: .zero, size: size)
                    let bgPath = Path(roundedRect: bgRect, cornerRadius: radius)
                    context.fill(bgPath, with: .color(backgroundColor))

                    let time = timeline.date.timeIntervalSinceReferenceDate
                    // Smooth 1.2-second cycle sweep
                    let cycle = (time * 0.85).truncatingRemainder(dividingBy: 1.4)
                    let beamWidth = max(18.0, size.width * 0.32)
                    let startX = -beamWidth
                    let endX = size.width + beamWidth
                    let currentX = startX + (endX - startX) * CGFloat(cycle / 1.4)

                    let beamRect = CGRect(x: currentX, y: 0, width: beamWidth, height: size.height)

                    context.clip(to: bgPath)
                    context.fill(
                        Path(roundedRect: beamRect, cornerRadius: radius),
                        with: .color(tint.opacity(0.85))
                    )
                }
            }
        } else {
            Canvas { context, size in
                let radius = size.height / 2.0
                let bgRect = CGRect(origin: .zero, size: size)
                context.fill(
                    Path(roundedRect: bgRect, cornerRadius: radius),
                    with: .color(backgroundColor)
                )

                let fillWidth = max(0, size.width * clampedProgress)
                if fillWidth > 0 {
                    let fillRect = CGRect(x: 0, y: 0, width: fillWidth, height: size.height)
                    context.fill(
                        Path(roundedRect: fillRect, cornerRadius: radius),
                        with: .color(tint)
                    )
                }
            }
        }
    }
}

// MARK: - Unified Apple Liquid Glass Scrubber Engine

enum LiquidGlassSliderAxis {
    case horizontal
    case vertical
}

enum LiquidGlassSliderTheme: Equatable {
    case darkNotch
    case darkCard
    case lightSurface
}

struct LiquidGlassSliderMetrics: Equatable {
    let restingBarThickness: CGFloat
    let hoverBarThickness: CGFloat
    let dragBarThickness: CGFloat
    let thumbLength: CGFloat
    let thumbBreadth: CGFloat
    let thumbCornerRadius: CGFloat

    static let standard = LiquidGlassSliderMetrics(
        restingBarThickness: 4.0,
        hoverBarThickness: 5.5,
        dragBarThickness: 6.5,
        thumbLength: 19.0,
        thumbBreadth: 13.0,
        thumbCornerRadius: 6.0
    )

    static let compact = LiquidGlassSliderMetrics(
        restingBarThickness: 4.0,
        hoverBarThickness: 5.2,
        dragBarThickness: 6.0,
        thumbLength: 16.5,
        thumbBreadth: 11.5,
        thumbCornerRadius: 5.5
    )
}

enum LiquidGlassSliderCursor {
    static func setPointingHand(_ active: Bool) {
        let targetCursor: NSCursor = active ? .pointingHand : .arrow
        if NSCursor.current != targetCursor {
            targetCursor.set()
        }
    }

    static func resetIfPointingHand() {
        if NSCursor.current == .pointingHand {
            NSCursor.arrow.set()
        }
    }
}

/// macOS Apple-standard frosted optical glass scrubber thumb with internal refraction.
struct LiquidGlassScrubberThumb: View {
    let width: CGFloat
    let height: CGFloat
    var cornerRadius: CGFloat = 6.0
    var barHeight: CGFloat = 4.0
    var thumbCoverage: CGFloat = 0.5
    let isHovering: Bool
    let isDragging: Bool
    let tint: Color
    var axis: LiquidGlassSliderAxis = .horizontal
    var theme: LiquidGlassSliderTheme = .darkNotch

    private var backdropColor: Color {
        switch theme {
        case .darkNotch:
            return Color.black.opacity(0.92)
        case .darkCard:
            return Color(red: 0.11, green: 0.11, blue: 0.12).opacity(0.94)
        case .lightSurface:
            return Color.white.opacity(0.86)
        }
    }

    private var shadowColors: [Color] {
        switch theme {
        case .lightSurface:
            return [
                Color.black.opacity(isDragging ? 0.24 : (isHovering ? 0.18 : 0.13)),
                Color.black.opacity(isDragging ? 0.09 : 0.05),
                Color.clear
            ]
        case .darkNotch, .darkCard:
            return [
                Color.black.opacity(isDragging ? 0.42 : (isHovering ? 0.32 : 0.24)),
                Color.black.opacity(isDragging ? 0.14 : 0.08),
                Color.clear
            ]
        }
    }

    var body: some View {
        let clampedCoverage = min(max(thumbCoverage, 0.0), 1.0)
        let entryWeight = min(max(clampedCoverage * 1.6, 0.0), 1.0)
        let majorDimension = axis == .horizontal ? width : height
        let dispersionCenter = axis == .horizontal
            ? UnitPoint(x: 0.24, y: 0.50)
            : UnitPoint(x: 0.50, y: 0.76)

        ZStack {
            // Layer 1: Directional Contact Shadow (Soft elliptical falloff without offscreen Gaussian blur)
            Ellipse()
                .fill(
                    EllipticalGradient(
                        colors: shadowColors,
                        center: .center,
                        startRadiusFraction: 0.15,
                        endRadiusFraction: 0.72
                    )
                )
                .frame(
                    width: width + (axis == .horizontal ? (isDragging ? 5.0 : 3.0) : (isDragging ? 4.0 : 2.5)),
                    height: height + (axis == .horizontal ? (isDragging ? 4.0 : 2.5) : (isDragging ? 5.0 : 3.0))
                )
                .offset(y: isDragging ? 1.8 : 1.0)

            // Layer 2: Optical Glass Chamber (See-through Fresnel glass with internal bar refraction & color reflection)
            ZStack {
                // 2a. Sub-surface Backdrop (Matches underlying surface so raw un-refracted track seam is hidden)
                backdropColor

                // 2b. Ambient Color Dispersion in Glass Volume (Soft radial falloff, zero blur pass)
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: theme == .lightSurface
                                ? [
                                    tint.opacity(0.32 * entryWeight),
                                    tint.opacity(0.10 * entryWeight),
                                    Color.clear
                                ]
                                : [
                                    tint.opacity(0.50 * entryWeight),
                                    tint.opacity(0.20 * entryWeight),
                                    Color.clear
                                ],
                            center: dispersionCenter,
                            startRadius: 0,
                            endRadius: majorDimension * 0.72
                        )
                    )
                    .frame(
                        width: axis == .horizontal ? width * 1.10 : width,
                        height: axis == .horizontal ? height : height * 1.10
                    )

                // 2c. Refracted & Magnified Track Core (Soft barrel fade without blur pass)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            stops: theme == .lightSurface
                                ? [
                                    .init(color: tint.opacity(0.72 * entryWeight), location: 0.0),
                                    .init(color: tint.opacity(0.54 * entryWeight), location: 0.28),
                                    .init(color: tint.opacity(0.24 * entryWeight), location: 0.56),
                                    .init(color: Color.black.opacity(0.10), location: 0.82),
                                    .init(color: Color.black.opacity(0.06), location: 1.0)
                                ]
                                : [
                                    .init(color: tint.opacity(0.86 * entryWeight), location: 0.0),
                                    .init(color: tint.opacity(0.68 * entryWeight), location: 0.28),
                                    .init(color: tint.opacity(0.32 * entryWeight), location: 0.56),
                                    .init(color: Color.white.opacity(0.22), location: 0.82),
                                    .init(color: Color.white.opacity(0.16), location: 1.0)
                                ],
                            startPoint: axis == .horizontal ? .leading : .bottom,
                            endPoint: axis == .horizontal ? .trailing : .top
                        )
                    )
                    .frame(
                        width: axis == .horizontal ? width * 1.06 : barHeight * 1.45,
                        height: axis == .horizontal ? barHeight * 1.45 : height * 1.06
                    )

                // 2d. Fresnel Translucent Glass Matrix (Clearer in the middle, frosted at curved surfaces)
                LinearGradient(
                    stops: theme == .lightSurface
                        ? [
                            .init(color: Color.white.opacity(0.85), location: 0.0),
                            .init(color: Color.white.opacity(0.48), location: 0.36),
                            .init(color: Color.white.opacity(0.38), location: 0.64),
                            .init(color: Color.white.opacity(0.72), location: 1.0)
                        ]
                        : [
                            .init(color: Color.white.opacity(0.46), location: 0.0),
                            .init(color: Color.white.opacity(0.20), location: 0.36),
                            .init(color: Color.white.opacity(0.18), location: 0.64),
                            .init(color: Color.white.opacity(0.34), location: 1.0)
                        ],
                    startPoint: axis == .horizontal ? .top : .leading,
                    endPoint: axis == .horizontal ? .bottom : .trailing
                )

                // 2e. Chromatic Inner Bevel Reflection (Soft crisp bevel without blur pass)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: theme == .lightSurface
                                ? [
                                    .init(color: tint.opacity(0.42 * entryWeight), location: 0.0),
                                    .init(color: Color.white.opacity(0.85), location: 0.45),
                                    .init(color: Color.black.opacity(0.10), location: 1.0)
                                ]
                                : [
                                    .init(color: tint.opacity(0.52 * entryWeight), location: 0.0),
                                    .init(color: Color.white.opacity(0.38), location: 0.45),
                                    .init(color: Color.white.opacity(0.18), location: 1.0)
                                ],
                            startPoint: axis == .horizontal ? .leading : .bottom,
                            endPoint: axis == .horizontal ? .trailing : .top
                        ),
                        lineWidth: 1.15
                    )
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

            // Layer 3: Precision Outer Glass Rim (Crisp Fresnel edge with subtle rim lighting)
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: theme == .lightSurface
                            ? [
                                .init(color: Color.white.opacity(0.96), location: 0.0),
                                .init(color: Color.black.opacity(0.14), location: 0.50),
                                .init(color: Color.black.opacity(0.22), location: 1.0)
                            ]
                            : [
                                .init(color: Color.white.opacity(0.88), location: 0.0),
                                .init(color: Color.white.opacity(0.45), location: 0.50),
                                .init(color: Color.white.opacity(0.24), location: 1.0)
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.7
                )
                .frame(width: width, height: height)
        }
        .scaleEffect(isDragging ? 1.22 : (isHovering ? 1.08 : 0.92))
        .opacity(1.0)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isDragging)
        .animation(.spring(response: 0.28, dampingFraction: 0.74), value: isHovering)
    }
}

/// Unified Apple Liquid Glass scrubber track supporting horizontal and vertical interactive adjustment.
struct LiquidGlassTrackBar: View {
    let progressFraction: Double
    let tint: Color
    let isHovering: Bool
    let isDragging: Bool
    var axis: LiquidGlassSliderAxis = .horizontal
    var theme: LiquidGlassSliderTheme = .darkNotch
    var metrics: LiquidGlassSliderMetrics = .standard
    var troughColorOverride: Color? = nil
    var isInteractive: Bool = true
    var useHighPriorityDrag: Bool = false
    let onDragChanged: (Double) -> Void
    let onDragEnded: (Double) -> Void

    private var defaultTroughFillColor: Color {
        if let troughColorOverride {
            return troughColorOverride
        }
        return theme == .lightSurface ? Color.black.opacity(0.10) : Color.white.opacity(0.14)
    }

    private var troughStrokeStops: [Gradient.Stop] {
        if theme == .lightSurface {
            return [
                .init(color: Color.black.opacity(0.14), location: 0.0),
                .init(color: Color.white.opacity(0.55), location: 1.0)
            ]
        }
        return [
            .init(color: Color.white.opacity(0.18), location: 0.0),
            .init(color: Color.white.opacity(0.04), location: 1.0)
        ]
    }

    private var fillStrokeStops: [Gradient.Stop] {
        if theme == .lightSurface {
            return [
                .init(color: Color.white.opacity(0.45), location: 0.0),
                .init(color: Color.black.opacity(0.08), location: 1.0)
            ]
        }
        return [
            .init(color: Color.white.opacity(0.40), location: 0.0),
            .init(color: Color.white.opacity(0.08), location: 1.0)
        ]
    }

    var body: some View {
        let clampedProgress = min(max(progressFraction, 0.0), 1.0)
        let barThickness: CGFloat = isDragging
            ? metrics.dragBarThickness
            : (isHovering ? metrics.hoverBarThickness : metrics.restingBarThickness)

        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let height = max(geo.size.height, 1)

            let trackContent = Group {
                if axis == .horizontal {
                    let thumbWidth = metrics.thumbLength
                    let thumbHeight = metrics.thumbBreadth
                    let filledWidth = CGFloat(clampedProgress) * width
                    let thumbOffset = max(0, min(max(0, width - thumbWidth), filledWidth - (thumbWidth / 2.0)))
                    let thumbCenter = thumbOffset + (thumbWidth / 2.0)
                    let barProgressWidth = clampedProgress <= 0
                        ? 0
                        : (clampedProgress >= 0.999 ? width : max(barThickness, thumbCenter))
                    let thumbCoverage = min(max((filledWidth - thumbOffset) / max(thumbWidth, 1), 0.0), 1.0)

                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(defaultTroughFillColor)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            stops: troughStrokeStops,
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.5
                                    )
                            )
                            .frame(width: width, height: barThickness)

                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(0.85),
                                        tint
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            stops: fillStrokeStops,
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.5
                                    )
                            )
                            .frame(width: barProgressWidth, height: barThickness)

                        LiquidGlassScrubberThumb(
                            width: thumbWidth,
                            height: thumbHeight,
                            cornerRadius: metrics.thumbCornerRadius,
                            barHeight: barThickness,
                            thumbCoverage: thumbCoverage,
                            isHovering: isHovering,
                            isDragging: isDragging,
                            tint: tint,
                            axis: .horizontal,
                            theme: theme
                        )
                        .offset(x: thumbOffset)
                    }
                    .frame(width: width, height: height, alignment: .center)
                } else {
                    let thumbWidth = metrics.thumbBreadth
                    let thumbHeight = metrics.thumbLength
                    let filledHeight = CGFloat(clampedProgress) * height
                    let thumbOffsetFromBottom = max(0, min(max(0, height - thumbHeight), filledHeight - (thumbHeight / 2.0)))
                    let thumbCenterFromBottom = thumbOffsetFromBottom + (thumbHeight / 2.0)
                    let barProgressHeight = clampedProgress <= 0
                        ? 0
                        : (clampedProgress >= 0.999 ? height : max(barThickness, thumbCenterFromBottom))
                    let thumbCoverage = min(max((filledHeight - thumbOffsetFromBottom) / max(thumbHeight, 1), 0.0), 1.0)

                    ZStack(alignment: .bottom) {
                        Capsule(style: .continuous)
                            .fill(defaultTroughFillColor)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            stops: troughStrokeStops,
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        ),
                                        lineWidth: 0.5
                                    )
                            )
                            .frame(width: barThickness, height: height)

                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(0.85),
                                        tint
                                    ],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            stops: fillStrokeStops,
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        ),
                                        lineWidth: 0.5
                                    )
                            )
                            .frame(width: barThickness, height: barProgressHeight)

                        LiquidGlassScrubberThumb(
                            width: thumbWidth,
                            height: thumbHeight,
                            cornerRadius: metrics.thumbCornerRadius,
                            barHeight: barThickness,
                            thumbCoverage: thumbCoverage,
                            isHovering: isHovering,
                            isDragging: isDragging,
                            tint: tint,
                            axis: .vertical,
                            theme: theme
                        )
                        .offset(y: -thumbOffsetFromBottom)
                    }
                    .frame(width: width, height: height, alignment: .center)
                }
            }
            .contentShape(Rectangle())

            if isInteractive {
                let scrubGesture = DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let normalized: Double
                        if axis == .horizontal {
                            normalized = min(max(value.location.x / width, 0.0), 1.0)
                        } else {
                            normalized = min(max(1.0 - (value.location.y / height), 0.0), 1.0)
                        }
                        onDragChanged(normalized)
                    }
                    .onEnded { value in
                        let normalized: Double
                        if axis == .horizontal {
                            normalized = min(max(value.location.x / width, 0.0), 1.0)
                        } else {
                            normalized = min(max(1.0 - (value.location.y / height), 0.0), 1.0)
                        }
                        onDragEnded(normalized)
                    }

                if useHighPriorityDrag {
                    trackContent.highPriorityGesture(scrubGesture)
                } else {
                    trackContent.gesture(scrubGesture)
                }
            } else {
                trackContent
            }
        }
    }
}
