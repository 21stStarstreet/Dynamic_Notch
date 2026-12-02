//
//  ControlCenterGlassStyle.swift
//  DynamicNotch
//
//  iOS 26 / macOS 26 Tahoe Liquid Glass lens primitives, specular rims,
//  edit-mode jiggle modifier, top-left remove badge, and bottom-right curved
//  resize arc handle for DynamicNotch Control Center.
//

import SwiftUI
import AppKit

// MARK: - Concentric Liquid Glass Tile Shape

struct LiquidGlassTileShape: InsettableShape {
    let gridSize: ControlGridSize
    var cellSize: CGFloat = 56.0
    var insetAmount: CGFloat = 0.0

    func inset(by amount: CGFloat) -> LiquidGlassTileShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard insetRect.width > 0, insetRect.height > 0 else { return Path() }

        switch gridSize {
        case .w1h1:
            return Circle().path(in: insetRect)
        case .w2h1, .w3h1, .w4h1, .w1h2:
            return Capsule(style: .continuous).path(in: insetRect)
        case .w2h2, .w3h2, .w4h2:
            let radius = max(8.0, 24.0 - insetAmount)
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: insetRect)
        }
    }
}

// MARK: - Liquid Glass Lens Surface

struct ControlCenterGlassLensSurface: View {
    let gridSize: ControlGridSize
    let cellSize: CGFloat
    var accentColor: Color = .white
    var isActive: Bool = false
    var isHovered: Bool = false
    var isPressed: Bool = false
    var isSelected: Bool = false
    var isDraggingOrResizing: Bool = false
    var isRecessedGroup: Bool = false
    var usesSolidActiveFill: Bool = false
    var usesVibrantAccentFill: Bool = false
    var useBlackIconBackground: Bool = false

    private var tileShape: LiquidGlassTileShape {
        LiquidGlassTileShape(gridSize: gridSize, cellSize: cellSize)
    }

    private var baseFillColor: Color {
        if isRecessedGroup {
            return Color(red: 0.09, green: 0.09, blue: 0.10)
        }
        if isActive && usesSolidActiveFill {
            return Color(white: isHovered ? 0.98 : 0.95)
        }
        if usesVibrantAccentFill {
            return useBlackIconBackground ? Color.black : accentColor
        }
        if isDraggingOrResizing {
            return Color(red: 0.19, green: 0.19, blue: 0.205)
        }
        return Color(
            red: isHovered ? 0.175 : 0.142,
            green: isHovered ? 0.175 : 0.142,
            blue: isHovered ? 0.188 : 0.152
        )
    }

    private var rimColor: Color {
        if isSelected {
            return Color.white.opacity(0.72)
        }
        if usesVibrantAccentFill {
            if useBlackIconBackground {
                return Color.white.opacity(isActive ? 0.45 : (isHovered ? 0.26 : 0.14))
            }
            return Color.white.opacity(isActive ? 0.55 : (isHovered ? 0.28 : 0.18))
        }
        if isActive && usesSolidActiveFill {
            return Color.white.opacity(0.65)
        }
        if isActive {
            return accentColor.opacity(0.38)
        }
        return Color.white.opacity(isHovered ? 0.13 : 0.08)
    }

    private var rimLineWidth: CGFloat {
        if isSelected { return 1.1 }
        if usesVibrantAccentFill && isActive { return 1.0 }
        return 0.5
    }

    var body: some View {
        ZStack {
            // Flat Apple Dark Mode platter or vibrant system color fill
            tileShape
                .fill(baseFillColor)
                .brightness((usesVibrantAccentFill && !useBlackIconBackground && isHovered) ? 0.06 : 0.0)

            // Uniform hairline perimeter stroke
            tileShape
                .strokeBorder(rimColor, lineWidth: rimLineWidth)
        }
        .shadow(
            color: (isDraggingOrResizing || isHovered)
                ? Color.black.opacity(isDraggingOrResizing ? 0.42 : 0.24)
                : .clear,
            radius: isDraggingOrResizing ? 10.0 : (isHovered ? 5.0 : 0.0),
            x: 0,
            y: isDraggingOrResizing ? 5.0 : (isHovered ? 2.5 : 0.0)
        )
        .scaleEffect(isPressed ? 0.96 : (isHovered && !isDraggingOrResizing ? 1.015 : 1.0))
        .animation(.spring(response: 0.20, dampingFraction: 0.78), value: isPressed)
        .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovered)
    }
}

// MARK: - Edit Mode Remove Badge ("-" Top-Left Dark Glass Pill)

struct ControlCenterRemoveBadge: View {
    let onRemove: () -> Void

    @State private var isHovered: Bool = false
    @State private var isPressed: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            onRemove()
        } label: {
            ZStack {
                Circle()
                    .fill(Color(white: isHovered ? 0.26 : 0.15).opacity(0.94))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(isHovered ? 0.56 : 0.34), lineWidth: 0.75)
                    )
                    .frame(width: 19, height: 19)
                    .shadow(color: Color.black.opacity(0.45), radius: 3, y: 1.5)

                Image(systemName: "minus")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.95))
            }
            .frame(width: 24, height: 24)
            .contentShape(Circle())
            .scaleEffect(isPressed ? 0.88 : (isHovered ? 1.12 : 1.0))
        }
        .buttonStyle(.plain)
        .help("Denetim Merkezinden Kaldır")
        .onHover { hovering in
            withAnimation(.spring(response: 0.18, dampingFraction: 0.78)) {
                isHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) { isPressed = true }
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.76)) { isPressed = false }
                }
        )
        .onDisappear {
            isPressed = false
        }
    }
}

// MARK: - iOS 26 Curved White Glass Corner Resize Handle (Bottom-Right)

struct ControlCenterResizeArcHandle: View {
    let gridSize: ControlGridSize
    let cellSize: CGFloat
    var isResizing: Bool = false

    @State private var isHovered: Bool = false

    private var cornerRadius: CGFloat {
        gridSize.cornerRadius(cellSize: cellSize)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Invisible hit area strictly scoped to the bottom-right 24x24 corner
            Color.clear
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())

            // Curved glass stroke clinging precisely along the bottom-right corner curvature
            BottomRightResizeArcShape(cornerRadius: cornerRadius)
                .stroke(
                    Color.white.opacity(isResizing ? 1.0 : (isHovered ? 0.96 : 0.80)),
                    style: StrokeStyle(
                        lineWidth: isResizing ? 3.8 : (isHovered ? 3.4 : 2.9),
                        lineCap: .round
                    )
                )
                .frame(width: 24, height: 24)
                .shadow(
                    color: Color.white.opacity((isResizing || isHovered) ? 0.35 : 0.14),
                    radius: (isResizing || isHovered) ? 4.0 : 2.0
                )
                .allowsHitTesting(false)
        }
        .frame(width: 24, height: 24)
        .scaleEffect(isResizing ? 1.08 : (isHovered ? 1.05 : 1.0), anchor: .bottomTrailing)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.76), value: isHovered)
        .animation(.spring(response: 0.22, dampingFraction: 0.76), value: isResizing)
        .onDisappear {
            isHovered = false
        }
    }
}

private struct BottomRightResizeArcShape: Shape {
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY - cornerRadius)
        let insetRadius = max(12.0, cornerRadius - 3.0)
        // 0° is pointing right (east); 90° is pointing down (south) in flipped SwiftUI coords
        path.addArc(
            center: center,
            radius: insetRadius,
            startAngle: .degrees(18),
            endAngle: .degrees(72),
            clockwise: false
        )
        return path
    }
}

// MARK: - Edit Mode Subtle iOS 26 Jiggle Modifier

struct ControlCenterJiggleModifier: ViewModifier {
    let isActive: Bool
    let isPaused: Bool
    let gridSize: ControlGridSize
    let phaseSeed: Int

    @State private var wobble: Bool = false

    private var amplitude: Double {
        switch gridSize {
        case .w1h1:
            return 1.85
        case .w2h1, .w1h2:
            return 1.35
        case .w3h1, .w4h1, .w2h2:
            return 0.95
        case .w3h2, .w4h2:
            return 0.70
        }
    }

    private var direction: Double {
        (phaseSeed % 2 == 0) ? 1.0 : -1.0
    }

    private var currentAngle: Double {
        guard isActive && !isPaused else { return 0.0 }
        return (wobble ? amplitude : -amplitude) * direction
    }

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(currentAngle))
            .onAppear {
                if isActive && !isPaused {
                    startWobble()
                }
            }
            .onChange(of: isActive) { _, active in
                if active && !isPaused {
                    startWobble()
                } else {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                        wobble = false
                    }
                }
            }
            .onChange(of: isPaused) { _, paused in
                if !paused && isActive {
                    startWobble()
                } else if paused {
                    withAnimation(.easeOut(duration: 0.12)) {
                        wobble = false
                    }
                }
            }
            .onDisappear {
                wobble = false
            }
    }

    private func startWobble() {
        wobble = false
        let delay = Double(abs(phaseSeed) % 5) * 0.028
        withAnimation(
            .easeInOut(duration: 0.13)
            .repeatForever(autoreverses: true)
            .delay(delay)
        ) {
            wobble = true
        }
    }
}

extension View {
    func controlCenterJiggle(
        isActive: Bool,
        isPaused: Bool,
        gridSize: ControlGridSize,
        phaseSeed: Int
    ) -> some View {
        modifier(
            ControlCenterJiggleModifier(
                isActive: isActive,
                isPaused: isPaused,
                gridSize: gridSize,
                phaseSeed: phaseSeed
            )
        )
    }
}
