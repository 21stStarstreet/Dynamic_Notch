// AppleTintedCapsuleButton.swift
// DynamicNotch / UI / Components
//
// Apple Dynamic Island "Borderless Tinted Capsule" button primitives.
// Zero-stroke dark translucent semantic fills paired with vibrant system foregrounds,
// concentric capsule geometry, and strict end-cap clearance padding rules.

import SwiftUI
import AppKit

enum AppleTintedCapsuleRole: Equatable {
    case primary
    case destructive
    case success
    case warning
    case neutral
    case custom(Color)

    var tintColor: Color {
        switch self {
        case .primary:           return Color(red: 0.04, green: 0.52, blue: 1.00) // Apple Blue #0A84FF
        case .destructive:       return Color(red: 1.00, green: 0.27, blue: 0.23) // Apple Red  #FF453A
        case .success:           return Color(red: 0.19, green: 0.82, blue: 0.35) // Apple Green #30D158
        case .warning:           return Color(red: 1.00, green: 0.62, blue: 0.04) // Apple Amber #FF9F0A
        case .neutral:           return .white
        case .custom(let color): return color
        }
    }

    var foregroundColor: Color {
        switch self {
        case .neutral: return Color.white.opacity(0.92)
        default:       return tintColor
        }
    }

    func backgroundOpacity(isHovered: Bool, isPressed: Bool, isDisabled: Bool = false) -> Double {
        if isDisabled {
            return 0.07
        }
        if self == .neutral {
            if isPressed { return 0.25 }
            if isHovered { return 0.19 }
            return 0.12
        }
        if isPressed { return 0.38 }
        if isHovered { return 0.32 }
        return 0.23
    }
}

enum AppleTintedCapsuleSize {
    case hero      // 44pt (concentric with 40pt notch corners at 16pt side margin)
    case standard  // 36pt (system alerts & confirmations, concentric with 32pt corners at 14pt margin)
    case compact   // 32pt (compact action docks & pills, concentric with 30pt corners at 14pt margin)
    case mini      // 28pt (tight inline composer & HUD toolbars)
    case micro     // 24pt (inline HUD output bars & compact card headers)

    var height: CGFloat {
        switch self {
        case .hero:     return 44.0
        case .standard: return 36.0
        case .compact:  return 32.0
        case .mini:     return 28.0
        case .micro:    return 24.0
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .hero:     return 14.0
        case .standard: return 13.0
        case .compact:  return 12.0
        case .mini:     return 11.0
        case .micro:    return 10.5
        }
    }

    /// Ensures label and icon always stay cleanly inside the flat zone clear of semicircular end-caps.
    var horizontalPadding: CGFloat {
        switch self {
        case .hero:     return 22.0
        case .standard: return 20.0
        case .compact:  return 18.0
        case .mini:     return 15.0
        case .micro:    return 12.5
        }
    }

    var iconSize: CGFloat {
        fontSize - 1.5
    }
}

struct AppleTintedCapsuleButton: View {
    let title: String
    var systemImage: String? = nil
    var trailingSystemImage: String? = nil
    let role: AppleTintedCapsuleRole
    var size: AppleTintedCapsuleSize = .standard
    var fillsWidth: Bool = true
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        AppleTintedCapsuleCustomButton(
            title: title,
            trailingSystemImage: trailingSystemImage,
            role: role,
            size: size,
            fillsWidth: fillsWidth,
            isLoading: isLoading,
            isDisabled: isDisabled,
            hasLeadingIcon: systemImage != nil,
            leadingIcon: {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: size.iconSize, weight: .semibold))
                }
            },
            action: action
        )
    }
}

struct AppleTintedCapsuleCustomButton<LeadingIcon: View>: View {
    let title: String
    var trailingSystemImage: String? = nil
    let role: AppleTintedCapsuleRole
    var size: AppleTintedCapsuleSize = .standard
    var fillsWidth: Bool = true
    var isLoading: Bool = false
    var isDisabled: Bool = false
    var hasLeadingIcon: Bool = true
    @ViewBuilder let leadingIcon: () -> LeadingIcon
    let action: () -> Void

    @State private var isHovered: Bool = false

    private var effectivelyDisabled: Bool {
        isDisabled || isLoading
    }

    private var computedHorizontalPadding: CGFloat {
        let hasIcon = hasLeadingIcon || trailingSystemImage != nil || isLoading
        return hasIcon ? size.horizontalPadding + 2.0 : size.horizontalPadding
    }

    var body: some View {
        Button {
            guard !effectivelyDisabled else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: size.iconSize, height: size.iconSize)
                } else if hasLeadingIcon {
                    leadingIcon()
                }

                Text(title)
                    .font(.system(size: size.fontSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)

                if let trailingSystemImage, !isLoading {
                    Image(systemName: trailingSystemImage)
                        .font(.system(size: size.iconSize, weight: .semibold))
                }
            }
            .foregroundStyle(isDisabled ? Color.white.opacity(0.30) : role.foregroundColor)
            .padding(.horizontal, computedHorizontalPadding)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: size.height)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(
            TintedCapsulePressStyle(
                role: role,
                isHovered: isHovered && !effectivelyDisabled,
                isDisabled: isDisabled
            )
        )
        .disabled(effectivelyDisabled)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

struct AppleTintedIconCircleButton: View {
    let systemImage: String
    var role: AppleTintedCapsuleRole = .neutral
    var diameter: CGFloat = 28.0
    var iconSize: CGFloat = 11.0
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        AppleTintedCustomCircleButton(
            role: role,
            diameter: diameter,
            isDisabled: isDisabled,
            content: {
                Image(systemName: systemImage)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(isDisabled ? Color.white.opacity(0.28) : role.foregroundColor)
            },
            action: action
        )
    }
}

struct AppleTintedCustomCircleButton<Content: View>: View {
    var role: AppleTintedCapsuleRole = .neutral
    var diameter: CGFloat = 28.0
    var isDisabled: Bool = false
    @ViewBuilder let content: () -> Content
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            guard !isDisabled else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            content()
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
        }
        .buttonStyle(
            TintedCirclePressStyle(
                role: role,
                isHovered: isHovered && !isDisabled,
                isDisabled: isDisabled
            )
        )
        .disabled(isDisabled)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

private struct TintedCapsulePressStyle: ButtonStyle {
    let role: AppleTintedCapsuleRole
    let isHovered: Bool
    let isDisabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let activePressed = configuration.isPressed && !isDisabled
        configuration.label
            .background(
                Capsule(style: .continuous)
                    .fill(
                        (isDisabled ? Color.white : role.tintColor).opacity(
                            role.backgroundOpacity(
                                isHovered: isHovered,
                                isPressed: activePressed,
                                isDisabled: isDisabled
                            )
                        )
                    )
            )
            .scaleEffect(activePressed ? 0.965 : 1.0)
            .animation(.easeOut(duration: 0.16), value: isHovered)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: activePressed)
    }
}

private struct TintedCirclePressStyle: ButtonStyle {
    let role: AppleTintedCapsuleRole
    let isHovered: Bool
    let isDisabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let activePressed = configuration.isPressed && !isDisabled
        configuration.label
            .background(
                Circle()
                    .fill(
                        (isDisabled ? Color.white : role.tintColor).opacity(
                            role.backgroundOpacity(
                                isHovered: isHovered,
                                isPressed: activePressed,
                                isDisabled: isDisabled
                            )
                        )
                    )
            )
            .scaleEffect(activePressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.16), value: isHovered)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: activePressed)
    }
}
