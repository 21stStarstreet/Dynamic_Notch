// ControlTilePrimitives.swift
// DynamicNotch / Features / ControlCenter / Tiles
//
// Shared Apple Liquid Glass card headers, horizontal bar shells, toggle buttons,
// live countdown text helpers, and generic utility tile scaffolds.

import SwiftUI

struct AppleTileCardHeader<Trailing: View>: View {
    let icon: String
    var iconColor: Color? = nil
    let title: String
    var subtitle: String? = nil
    var trailingIcon: String = "chevron.right"
    var isCompactWidth: Bool = false
    var showSubtitleOnCompact: Bool = false
    var helpText: String = ""
    let onExecute: () -> Void
    @ViewBuilder var trailingAccessory: () -> Trailing

    @State private var isHovered: Bool = false

    init(
        icon: String,
        iconColor: Color? = nil,
        title: String,
        subtitle: String? = nil,
        trailingIcon: String = "chevron.right",
        isCompactWidth: Bool = false,
        showSubtitleOnCompact: Bool = false,
        helpText: String = "",
        onExecute: @escaping () -> Void,
        @ViewBuilder trailingAccessory: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.icon = icon
        self.iconColor = iconColor
        self.title = title
        self.subtitle = subtitle
        self.trailingIcon = trailingIcon
        self.isCompactWidth = isCompactWidth
        self.showSubtitleOnCompact = showSubtitleOnCompact
        self.helpText = helpText
        self.onExecute = onExecute
        self.trailingAccessory = trailingAccessory
    }

    var body: some View {
        let displaysSubtitle = (subtitle != nil) && (!isCompactWidth || showSubtitleOnCompact)
        HStack(alignment: displaysSubtitle ? .top : .center, spacing: 6) {
            Button {
                onExecute()
            } label: {
                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Image(systemName: icon)
                            .font(.system(size: isCompactWidth ? 10.5 : 11.5, weight: .semibold))
                            .foregroundColor(iconColor ?? .white.opacity(isHovered ? 0.96 : 0.78))

                        Text(title)
                            .font(.system(size: isCompactWidth ? 10.5 : 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }

                    if let subtitle, displaysSubtitle {
                        Text(subtitle)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(ControlTilePressStyle())
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.14)) {
                    isHovered = hovering
                }
            }
            .help(helpText)

            trailingAccessory()

            Button {
                onExecute()
            } label: {
                Image(systemName: trailingIcon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(isHovered ? 0.78 : 0.36))
                    .padding(.top, displaysSubtitle ? 2 : 0)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ControlTilePressStyle())
            .help(helpText)
        }
    }
}

struct AppleHorizontalBarShell<Content: View>: View {
    let gridSize: ControlGridSize
    let cellSize: CGFloat
    var accentColor: Color = .white
    let icon: String
    var iconColor: Color? = nil
    var isLauncherActive: Bool = false
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let helpText: String
    let onExecute: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var isLauncherHovered: Bool = false

    private var isWide4: Bool { gridSize == .w4h1 }

    var body: some View {
        ZStack {
            ControlCenterGlassLensSurface(
                gridSize: gridSize,
                cellSize: cellSize,
                accentColor: accentColor,
                isActive: false,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing
            )

            HStack(spacing: isWide4 ? 8 : 6) {
                Button {
                    onExecute()
                } label: {
                    Image(systemName: icon)
                        .font(.system(size: isWide4 ? 14.5 : 13.5, weight: .semibold))
                        .foregroundColor(
                            isLauncherActive
                                ? Color.black.opacity(0.88)
                                : (iconColor ?? .white.opacity(isLauncherHovered ? 0.98 : 0.74))
                        )
                        .frame(width: isWide4 ? 34 : 28, height: 40)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    isLauncherActive
                                        ? Color(white: isLauncherHovered ? 1.0 : 0.96)
                                        : Color.white.opacity(isLauncherHovered ? 0.10 : 0.0)
                                )
                        )
                }
                .buttonStyle(ControlTilePressStyle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isLauncherHovered = hovering
                    }
                }
                .help(helpText)

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 1, height: 18)

                content()
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
            }
            .padding(.horizontal, 8)
        }
    }
}

struct AppleControlToggleButton<ShapeType: InsettableShape>: View {
    var icon: String? = nil
    let title: String
    var subtitle: String? = nil
    let isActive: Bool
    let shape: ShapeType
    var fontSize: CGFloat = 12.5
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: max(10, fontSize - 1.5), weight: isActive ? .bold : .semibold))
                }

                if let subtitle, !subtitle.isEmpty {
                    VStack(alignment: .leading, spacing: 0.5) {
                        Text(title)
                            .font(.system(size: fontSize, weight: isActive ? .bold : .semibold))
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .opacity(0.68)
                            .lineLimit(1)
                    }
                } else {
                    Text(title)
                        .font(.system(size: fontSize, weight: isActive ? .bold : .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundColor(
                isActive
                    ? Color.black.opacity(0.88)
                    : Color.white.opacity(isHovered ? 0.96 : 0.76)
            )
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                Group {
                    if isActive {
                        shape.fill(Color(white: isHovered ? 1.0 : 0.96))
                    } else {
                        AppleSpaceHairlineSurface(shape: shape, isHovered: isHovered)
                    }
                }
            )
        }
        .buttonStyle(ControlTilePressStyle())
        .help(helpText)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

struct GenericUtilityTileContent: View {
    let kind: ControlModuleKind
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    var body: some View {
        StandardSymbolTileScaffold(
            kind: kind,
            gridSize: gridSize,
            cellSize: cellSize,
            isActive: false,
            activeSubtitle: kind.subtitle,
            isHovered: isHovered,
            isPressed: isPressed,
            isSelected: isSelected,
            isDraggingOrResizing: isDraggingOrResizing,
            onExecute: onExecute
        )
    }
}

struct LiveTimerCountdownText: View {
    let timer: TimerItem
    let font: Font
    let color: Color
    var lineLimit: Int = 1
    var minimumScaleFactor: CGFloat = 1.0

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible

    var body: some View {
        if timer.isPaused || timer.isExpired || !isNotchContentVisible {
            label(at: Date())
        } else {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                label(at: context.date)
            }
        }
    }

    private func label(at date: Date) -> some View {
        Text(timer.compactFormattedRemaining(at: date))
            .font(font)
            .foregroundColor(color)
            .lineLimit(lineLimit)
            .minimumScaleFactor(minimumScaleFactor)
    }
}

struct LiveKeepAwakeSubtitleText: View {
    @ObservedObject var keepAwake: KeepAwakeManager
    let font: Font
    let color: Color
    var lineLimit: Int = 1

    @Environment(\.isNotchContentVisible) private var isNotchContentVisible

    var body: some View {
        if keepAwake.expiresAt != nil && isNotchContentVisible {
            TimelineView(.periodic(from: .now, by: 30.0)) { context in
                Text(keepAwake.statusSubtitle(at: context.date))
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(lineLimit)
            }
        } else {
            Text(keepAwake.statusSubtitle())
                .font(font)
                .foregroundColor(color)
                .lineLimit(lineLimit)
        }
    }
}

struct StandardSymbolTileScaffold: View {
    let kind: ControlModuleKind
    let gridSize: ControlGridSize
    let cellSize: CGFloat
    var isActive: Bool = false
    var countBadge: Int? = nil
    var activeBadgeText: String? = nil
    var activeSubtitle: String? = nil
    var compactCenterText: String? = nil
    var liveTimer: TimerItem? = nil
    var liveKeepAwake: KeepAwakeManager? = nil
    var iconOverride: String? = nil
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    @Environment(\.controlCenterUseBlackIconBackgrounds) private var useBlackIconBackgrounds

    private var iconName: String {
        iconOverride ?? kind.systemImage
    }

    var body: some View {
        Button {
            onExecute()
        } label: {
            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: kind.accentColor,
                    isActive: isActive,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing,
                    usesSolidActiveFill: false,
                    usesVibrantAccentFill: (gridSize == .w1h1 || gridSize == .w1h2),
                    useBlackIconBackground: useBlackIconBackgrounds
                )

                switch gridSize {
                case .w1h1, .w1h2:
                    w1h1Content
                case .w2h1, .w3h1, .w4h1:
                    horizontalBannerContent
                case .w2h2, .w3h2, .w4h2:
                    w2h2CardContent
                }
            }
        }
        .buttonStyle(ControlTilePressStyle())
    }

    private var w1h1Content: some View {
        ZStack(alignment: .topTrailing) {
            if let liveTimer {
                VStack(spacing: 1) {
                    Image(systemName: iconName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    LiveTimerCountdownText(
                        timer: liveTimer,
                        font: .system(size: 10, weight: .bold, design: .monospaced),
                        color: .white,
                        lineLimit: 1,
                        minimumScaleFactor: 0.75
                    )
                }
                .padding(.horizontal, 4)
            } else if let compactCenterText {
                VStack(spacing: 1) {
                    Image(systemName: iconName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Text(compactCenterText)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 4)
            } else {
                Image(systemName: iconName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
            }

            if let countBadge, countBadge > 0 {
                Text("\(min(countBadge, 99))")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundColor(Color.black.opacity(0.88))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white)
                    )
                    .offset(x: 9, y: -9)
            }
        }
    }

    private var horizontalBannerContent: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
                    .frame(width: 34, height: 34)

                Image(systemName: iconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                if let liveTimer {
                    LiveTimerCountdownText(
                        timer: liveTimer,
                        font: .system(size: 9.5, weight: .medium),
                        color: .white.opacity(isActive ? 0.85 : 0.54)
                    )
                } else if let liveKeepAwake {
                    LiveKeepAwakeSubtitleText(
                        keepAwake: liveKeepAwake,
                        font: .system(size: 9.5, weight: .medium),
                        color: .white.opacity(isActive ? 0.85 : 0.54)
                    )
                } else {
                    Text(activeBadgeText ?? activeSubtitle ?? kind.subtitle)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(isActive ? 0.85 : 0.54))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            if let countBadge, countBadge > 0 {
                Text("\(countBadge)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
        }
        .padding(.horizontal, 11)
    }

    private var w2h2CardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 36, height: 36)

                    Image(systemName: iconName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }

                Spacer()

                if let countBadge, countBadge > 0 {
                    Text("\(countBadge)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
            }

            Spacer(minLength: 6)

            Text(kind.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)

            if let liveTimer {
                LiveTimerCountdownText(
                    timer: liveTimer,
                    font: .system(size: 10.5, weight: .regular),
                    color: .white.opacity(isActive ? 0.85 : 0.54),
                    lineLimit: 2
                )
                .padding(.top, 1.5)
            } else if let liveKeepAwake {
                LiveKeepAwakeSubtitleText(
                    keepAwake: liveKeepAwake,
                    font: .system(size: 10.5, weight: .regular),
                    color: .white.opacity(isActive ? 0.85 : 0.54),
                    lineLimit: 2
                )
                .padding(.top, 1.5)
            } else {
                Text(activeBadgeText ?? activeSubtitle ?? kind.subtitle)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(.white.opacity(isActive ? 0.85 : 0.54))
                    .lineLimit(2)
                    .padding(.top, 1.5)
            }
        }
        .padding(12)
    }
}

struct ControlTilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
