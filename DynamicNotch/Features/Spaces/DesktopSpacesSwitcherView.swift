// DesktopSpacesSwitcherView.swift
// DynamicNotch / Features / Spaces

import SwiftUI
import AppKit

struct DesktopCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

// MARK: - Desktop Spaces Switcher View (Mission Control Spaces Switcher)

struct DesktopSpacesSwitcherView: View {

    let viewModel: NotchViewModel
    let metrics: QuickActionMenuMetrics
    let onBack: () -> Void

    @State private var groups: [DisplaySpacesGroup] = []
    @State private var selectedGroupUUID: String = ""
    @State private var hoveredSpaceID: UInt64? = nil
    @State private var hoveredDisplayUUID: String? = nil
    @State private var isAccessibilityTrusted: Bool = AXIsProcessTrusted()

    private let scrollEdgeBleed: CGFloat = 4.0
    private let activeBlue = AppleTintedCapsuleRole.primary.tintColor

    private var activeSpaces: [DesktopSpace] {
        groups.first(where: { $0.displayUUID == selectedGroupUUID })?.spaces ?? []
    }

    private var cardSpacing: CGFloat {
        activeSpaces.count >= 4 ? 7.0 : 8.0
    }

    private var availableListHeight: CGFloat {
        let extraHeader: CGFloat = (!isAccessibilityTrusted ? 42.0 : 0.0) + (groups.count > 1 ? 38.0 : 0.0)
        return max(
            84.0,
            metrics.totalBodyHeight - metrics.topClearanceBelowCutout - metrics.bottomInnerPadding - 38.0 - 54.0 - extraHeader
        )
    }

    private var needsScroll: Bool {
        let count = activeSpaces.count
        guard count > 0 else { return false }
        let requiredHeight = CGFloat(count) * cardHeightForCount(count)
            + CGFloat(max(0, count - 1)) * cardSpacing
            + 4.0
        return requiredHeight > availableListHeight
    }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Header Bar (Symmetrical Back, Title, Placeholder)
            headerBar
                .padding(.horizontal, metrics.horizontalInnerPadding)
                .padding(.bottom, 10)

            // MARK: - Accessibility Notice Pill (if permission required)
            if !isAccessibilityTrusted {
                accessibilityNoticePill
                    .padding(.horizontal, metrics.horizontalInnerPadding)
                    .padding(.bottom, 10)
            }

            // MARK: - Multi-Display Selector Tabs (if 2+ monitors)
            if groups.count > 1 {
                displayTabs
                    .padding(.horizontal, metrics.horizontalInnerPadding)
                    .padding(.bottom, 10)
            }

            // MARK: - Desktop Cards List
            if activeSpaces.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.40))
                    Text("Masaüstüler Aranıyor...")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.60))
                }
                .padding(.horizontal, metrics.horizontalInnerPadding)
                .frame(maxHeight: .infinity)
            } else if !needsScroll {
                VStack(spacing: cardSpacing) {
                    ForEach(activeSpaces) { space in
                        desktopCard(for: space, height: cardHeightForCount(activeSpaces.count))
                    }
                }
                .padding(.horizontal, metrics.horizontalInnerPadding)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: cardSpacing) {
                        ForEach(activeSpaces) { space in
                            desktopCard(for: space, height: cardHeightForCount(activeSpaces.count))
                        }
                    }
                    .padding(.horizontal, scrollEdgeBleed)
                    .padding(.vertical, 4.0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, max(0, metrics.horizontalInnerPadding - scrollEdgeBleed))
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.025),
                            .init(color: .black, location: 0.90),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onHover { hovering in
                    viewModel.setHoveringInteractiveScrollZone(hovering)
                }
                .onDisappear {
                    viewModel.setHoveringInteractiveScrollZone(false)
                }
            }

            Spacer(minLength: 10)

            // MARK: - Footer Button: Mission Control (Borderless Tinted Capsule)
            footerMissionControlButton
                .padding(.horizontal, metrics.horizontalInnerPadding)
        }
        .padding(.top, metrics.topCutoutHeight + metrics.topClearanceBelowCutout)
        .padding(.bottom, metrics.bottomInnerPadding)
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .top)
        .onAppear {
            refreshSpaces()
            isAccessibilityTrusted = AXIsProcessTrusted()
        }
        .onDisappear {
            viewModel.setHoveringInteractiveScrollZone(false)
        }
    }

    private func cardHeightForCount(_ count: Int) -> CGFloat {
        switch count {
        case 1:
            return 50.0
        case 2:
            return 48.0
        case 3:
            return 44.0
        default:
            return 42.0
        }
    }

    private var headerBar: some View {
        HStack(spacing: 0) {
            AppleTintedIconCircleButton(
                systemImage: "chevron.left",
                role: .neutral,
                diameter: 28,
                iconSize: 11
            ) {
                onBack()
            }
            .help("Geri (Hızlı Erişim)")

            Spacer()

            VStack(spacing: 1.5) {
                Text("Masaüstüler")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)

                if !activeSpaces.isEmpty {
                    Text("\(activeSpaces.count) Alan")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.50))
                }
            }

            Spacer()

            Color.clear
                .frame(width: 28, height: 28)
        }
        .frame(height: 28)
    }

    private var accessibilityNoticePill: some View {
        AppleTintedCapsuleButton(
            title: "Erişilebilirlik İzni Ver",
            systemImage: "exclamationmark.triangle.fill",
            role: .warning,
            size: .compact
        ) {
            let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
        .help("macOS Sistem Ayarları > Gizlilik ve Güvenlik > Erişilebilirlik iznini aç")
    }

    private var displayTabs: some View {
        HStack(spacing: 6) {
            ForEach(groups) { group in
                let isSelected = (group.displayUUID == selectedGroupUUID)
                let isHovered = (hoveredDisplayUUID == group.displayUUID)

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        selectedGroupUUID = group.displayUUID
                    }
                } label: {
                    Text(group.displayName)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(
                            isSelected
                                ? activeBlue
                                : Color.white.opacity(isHovered ? 0.94 : 0.72)
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                        .padding(.horizontal, 15)
                        .frame(height: 28)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    isSelected
                                        ? activeBlue.opacity(isHovered ? 0.30 : 0.23)
                                        : Color.white.opacity(isHovered ? 0.18 : 0.11)
                                )
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.16)) {
                        hoveredDisplayUUID = hovering ? group.displayUUID : nil
                    }
                }
            }
        }
    }

    private var footerMissionControlButton: some View {
        AppleTintedCapsuleButton(
            title: "Mission Control'ü Aç",
            systemImage: "rectangle.3.group.fill",
            role: .primary,
            size: .hero
        ) {
            viewModel.windowController?.notifyMissionControlLaunching()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
            }
        }
        .help("Tüm masaüstüleri ve pencereleri görmek için Mission Control'ü aç")
    }

    private func refreshSpaces() {
        let currentScreen = ScreenHelper.screen(containing: NSEvent.mouseLocation) ?? ScreenHelper.targetScreen
        let meta = SkyLightSpaceBridge.shared.displayMetadataSnapshot(for: currentScreen)
        DispatchQueue.global(qos: .userInitiated).async {
            let fetched = SkyLightSpaceBridge.shared.fetchAllSpaceGroups(
                targetUUID: meta.targetUUID,
                displayNames: meta.displayNames
            )
            DispatchQueue.main.async {
                if self.groups != fetched {
                    self.groups = fetched
                }
                if self.selectedGroupUUID.isEmpty || !fetched.contains(where: { $0.displayUUID == self.selectedGroupUUID }) {
                    let nextUUID = fetched.first(where: { $0.isTargetDisplay })?.displayUUID ?? fetched.first?.displayUUID ?? ""
                    if self.selectedGroupUUID != nextUUID {
                        self.selectedGroupUUID = nextUUID
                    }
                }
            }
        }
    }

    private func desktopCard(for space: DesktopSpace, height: CGFloat) -> some View {
        let isHovered = (hoveredSpaceID == space.id)
        let leadingBadgeInset = max(7.0, (height - 28.0) / 2.0)
        let trailingGlyphPadding = max(16.0, height * 0.38)

        return Button {
            handleSelectSpace(space)
        } label: {
            HStack(spacing: 10) {
                cardIcon(for: space, isHovered: isHovered)

                cardLabel(for: space)

                Spacer(minLength: 6)

                cardStatus(for: space, isHovered: isHovered)
            }
            .padding(.leading, leadingBadgeInset)
            .padding(.trailing, trailingGlyphPadding)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        space.isCurrent
                            ? activeBlue.opacity(isHovered ? 0.31 : 0.23)
                            : Color.white.opacity(isHovered ? 0.18 : 0.10)
                    )
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(DesktopCardButtonStyle())
        .help(space.isCurrent ? "Şu an bu masaüstündesiniz" : "\(space.name) masaüstüne geç")
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
                hoveredSpaceID = hovering ? space.id : nil
            }
        }
    }

    @ViewBuilder
    private func cardIcon(for space: DesktopSpace, isHovered: Bool) -> some View {
        ZStack {
            Circle()
                .fill(
                    space.isCurrent
                        ? activeBlue.opacity(0.28)
                        : Color.white.opacity(isHovered ? 0.19 : 0.12)
                )

            if space.isFullscreenApp {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(space.isCurrent ? activeBlue : .white.opacity(0.92))
            } else {
                Text("\(space.index)")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(space.isCurrent ? activeBlue : .white.opacity(0.92))
            }
        }
        .frame(width: 28, height: 28)
    }

    @ViewBuilder
    private func cardLabel(for space: DesktopSpace) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            Text(space.name)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(space.isCurrent ? activeBlue : .white.opacity(0.92))
                .lineLimit(1)

            Text(space.isCurrent ? "Şu anki masaüstü" : (space.isFullscreenApp ? "Tam Ekran Uygulama" : "Geçiş için tıkla"))
                .font(.system(size: 9.5, weight: space.isCurrent ? .medium : .regular))
                .foregroundStyle(space.isCurrent ? activeBlue.opacity(0.75) : .white.opacity(0.48))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func cardStatus(for space: DesktopSpace, isHovered: Bool) -> some View {
        if space.isCurrent {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(activeBlue)
        } else {
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(isHovered ? 0.88 : 0.36))
                .offset(x: isHovered ? 2 : 0)
        }
    }

    private func handleSelectSpace(_ space: DesktopSpace) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        if space.isCurrent {
            viewModel.collapseToIdleOrCompact()
            return
        }

        let targetSpace = space
        let spacesList = activeSpaces

        viewModel.collapseToIdleOrCompact()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            SkyLightSpaceBridge.shared.switchToSpaceSafely(
                targetSpace: targetSpace,
                allSpaces: spacesList
            )
        }
    }
}
