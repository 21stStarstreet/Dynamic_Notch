// NotchContainer.swift
// DynamicNotch / UI / Components
//
// Root SwiftUI container hosted inside NotchWindowController's NotchHostingView.
//
// 3-State Visual Architecture
// ───────────────────────────
// 1. Completely Hidden (`!viewModel.hasActiveContent`):
//    • Renders with 0 opacity behind the physical camera cutout — nothing is
//      shown on screen when there is no active action.
// 2. Compact Mode (`viewModel.hasActiveContent && !viewModel.isExpanded`):
//    • Displays ONLY `CompactNotchWingsView` flanking the physical camera cutout
//      (e.g. mini album art on left, live audio visualizer on right).
// 3. Expanded Mode (`viewModel.hasActiveContent && viewModel.isExpanded`):
//    • Triggered on mouse hover (over an active LiveActivity) or on an Alert.
//    • Displays the full expanded card below the physical camera cutout.

import SwiftUI
import AppKit

private struct NotchContentVisibleKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var isNotchContentVisible: Bool {
        get { self[NotchContentVisibleKey.self] }
        set { self[NotchContentVisibleKey.self] = newValue }
    }
}

struct NotchContainerView: View {

    @ObservedObject var viewModel: NotchViewModel

    @State private var orbDragOffset: CGFloat = 0.0
    @State private var isDraggingOrb: Bool = false
    @State private var isHoveringOrb: Bool = false
    @State private var leftOrbDragOffset: CGFloat = 0.0
    @State private var isDraggingLeftOrb: Bool = false
    @State private var isHoveringLeftOrb: Bool = false

    private var screen: NSScreen {
        ScreenHelper.targetScreen
    }

    private var isFloating: Bool {
        NotchPositionCalculator.isFloatingCapsule(for: screen)
    }

    private var floatingTopOffset: CGFloat {
        NotchPositionCalculator.floatingTopOffset(for: screen)
    }

    private var topCutoutClearance: CGFloat {
        isFloating ? 0.0 : NotchPositionCalculator.effectiveNotchHeight(for: screen)
    }

    private var physicalCutoutWidth: CGFloat {
        NotchPositionCalculator.notchBaseWidth(for: screen)
    }

    private var presentationSpec: ContentPresentationSpec {
        ContentPresentationSpec.resolve(
            displayedContent: viewModel.displayedContent,
            displayedCompactActivity: viewModel.displayedCompactActivity,
            isExpanded: viewModel.isExpanded,
            hasActiveContent: viewModel.hasActiveContent,
            isCompactWingsSwappingOut: viewModel.isCompactWingsSwappingOut,
            isMenuBarDodging: viewModel.isMenuBarDodging,
            isFloating: isFloating,
            topCutoutClearance: topCutoutClearance,
            effectivePillSize: effectivePillSize,
            isAudioRouteExpanded: VolumeHUDViewModel.shared.isAudioRouteExpanded
        )
    }

    private var effectivePillSize: CGSize {
        if viewModel.isMenuBarDodging && !viewModel.isShowingOnboardingOrGreeting {
            return NotchPositionCalculator.hiddenFrame(for: screen).size
        }
        var size = viewModel.pillSize
        if !isFloating {
            // Floor Clamping (Taban Bariyeri):
            // Yay (spring) animasyonu dalgalanması (undershoot) sırasında sanal çentik
            // hiçbir zaman fiziksel MacBook donanım çentiğinin boyutlarının altına inemez.
            // Bu sayede gerçek çentik sınırların dışına taşmaz ve alttan çıkıntı yapmaz.
            size.height = max(size.height, topCutoutClearance)
            size.width  = max(size.width, physicalCutoutWidth)
        }
        return size
    }

    private var collapsedContentScaleX: CGFloat {
        let targetW   = max(viewModel.pillSize.width, 1)
        let expandedW = max(viewModel.expandedContentSize.width, 1)
        return min(0.92, max(0.42, targetW / expandedW))
    }

    private var collapsedContentScaleY: CGFloat {
        let targetH   = max(viewModel.pillSize.height, 1)
        let expandedH = max(viewModel.expandedContentSize.height, 1)
        return min(0.75, max(0.30, targetH / expandedH))
    }

    var body: some View {
        ZStack(alignment: .top) {
            mainNotchCard
                .offset(y: isFloating ? floatingTopOffset : 0)
                .scaleEffect(viewModel.isScreenTransferring ? 0.72 : 1.0, anchor: .top)
                .offset(y: viewModel.isScreenTransferring ? -10 : 0)
                .opacity(viewModel.isScreenTransferring ? 0.0 : 1.0)

            // SATELLITE ORB: Flanking secondary Live Activity (120 FPS lockstep sync with notch width!)
            if viewModel.hasSecondaryLiveActivity, let secondary = viewModel.secondaryLiveActivity {
                SatelliteOrbView(
                    content: secondary,
                    isDragging: isDraggingOrb
                )
                .scaleEffect(isDraggingOrb ? 0.92 : (isHoveringOrb ? 1.04 : ((viewModel.isCompactWingsSwappingOut || viewModel.isMenuBarDodging || viewModel.isScreenTransferring) ? 0.35 : 1.0)))
                .opacity((viewModel.isCompactWingsSwappingOut || viewModel.isMenuBarDodging || viewModel.isScreenTransferring) ? 0.0 : 1.0)
                .offset(
                    x: (effectivePillSize.width / 2.0) + (isFloating ? 8.0 : NotchPositionCalculator.orbGap) + (SatelliteOrbView.diameter / 2.0) + orbDragOffset,
                    y: (isFloating ? floatingTopOffset : 0) + (isFloating ? ((effectivePillSize.height - SatelliteOrbView.diameter) / 2.0) : max(2.0, (topCutoutClearance - SatelliteOrbView.diameter) / 2.0))
                )
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isHoveringOrb = hovering
                    }
                }
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDraggingOrb = true
                            let dx = value.translation.width
                            if dx < 0 {
                                // Dragging left towards notch center
                                let maxDrag: CGFloat = -42.0
                                if dx < maxDrag {
                                    let excess = dx - maxDrag
                                    orbDragOffset = maxDrag + (excess * 0.20)
                                } else {
                                    orbDragOffset = dx
                                }
                            } else {
                                // Rubber band resistance if dragging right
                                orbDragOffset = dx * 0.18
                            }
                        }
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            let totalTravel = hypot(dx, dy)
                            let predictedDx = value.predictedEndTranslation.width
                            let swapThreshold: CGFloat = -16.0

                            isDraggingOrb = false

                            let isTap = totalTravel < 8.0
                            let isDragToCenter = dx <= swapThreshold || predictedDx <= swapThreshold

                            if isTap || isDragToCenter {
                                // Clicked / tapped or dragged into notch -> Swap activities with Apple fluid spring!
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                                    orbDragOffset = 0.0
                                    viewModel.swapLiveActivities()
                                }
                            } else {
                                // Rebound back to rest position
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) {
                                    orbDragOffset = 0.0
                                }
                            }
                        }
                )
                .transition(
                    .asymmetric(
                        insertion: .scale(scale: 0.18, anchor: .leading)
                            .combined(with: .offset(x: -16, y: 0))
                            .combined(with: .opacity),
                        removal: .scale(scale: 0.18, anchor: .leading)
                            .combined(with: .offset(x: -16, y: 0))
                            .combined(with: .opacity)
                    )
                )
            }

            // LEFT SATELLITE ORB: Flanking left side for concurrent Alert or Secondary Live Activity
            if viewModel.hasLeftSatelliteOrb, let leftContent = viewModel.leftSatelliteContent {
                SatelliteOrbView(
                    content: leftContent,
                    isDragging: isDraggingLeftOrb
                )
                .scaleEffect(isDraggingLeftOrb ? 0.92 : (isHoveringLeftOrb ? 1.04 : ((viewModel.isCompactWingsSwappingOut || viewModel.isMenuBarDodging || viewModel.isScreenTransferring) ? 0.35 : 1.0)))
                .opacity((viewModel.isCompactWingsSwappingOut || viewModel.isMenuBarDodging || viewModel.isScreenTransferring) ? 0.0 : 1.0)
                .offset(
                    x: -((effectivePillSize.width / 2.0) + (isFloating ? 8.0 : NotchPositionCalculator.orbGap) + (SatelliteOrbView.diameter / 2.0)) + leftOrbDragOffset,
                    y: (isFloating ? floatingTopOffset : 0) + (isFloating ? ((effectivePillSize.height - SatelliteOrbView.diameter) / 2.0) : max(2.0, (topCutoutClearance - SatelliteOrbView.diameter) / 2.0))
                )
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isHoveringLeftOrb = hovering
                    }
                }
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDraggingLeftOrb = true
                            let dx = value.translation.width
                            if dx > 0 {
                                // Dragging right towards notch center
                                let maxDrag: CGFloat = 42.0
                                if dx > maxDrag {
                                    let excess = dx - maxDrag
                                    leftOrbDragOffset = maxDrag + (excess * 0.20)
                                } else {
                                    leftOrbDragOffset = dx
                                }
                            } else {
                                // Rubber band resistance if dragging left
                                leftOrbDragOffset = dx * 0.18
                            }
                        }
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            let dist = sqrt(dx * dx + dy * dy)
                            let isTap = dist < 4.0
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) {
                                leftOrbDragOffset = 0.0
                                isDraggingLeftOrb = false
                            }
                            if isTap || dx > 24.0 {
                                viewModel.promoteLeftSatelliteToMainNotch()
                            }
                        }
                )
                .transition(
                    .asymmetric(
                        insertion: .scale(scale: 0.18, anchor: .trailing)
                            .combined(with: .offset(x: 16, y: 0))
                            .combined(with: .opacity),
                        removal: .scale(scale: 0.18, anchor: .trailing)
                            .combined(with: .offset(x: 16, y: 0))
                            .combined(with: .opacity)
                    )
                )
            }
        }
        .animation(
            .spring(response: 0.38, dampingFraction: 0.68),
            value: viewModel.hasSecondaryLiveActivity
        )
        .animation(
            .spring(response: 0.38, dampingFraction: 0.68),
            value: viewModel.hasLeftSatelliteOrb
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func mainNotchCardBody(spec: ContentPresentationSpec) -> some View {
        ZStack(alignment: (isFloating && (!viewModel.isExpanded || viewModel.displayedContent == .welcomeGreeting)) ? .center : .top) {
            // Pure black Dynamic Notch silhouette sized directly to `pillSize`
            // so the path morphs at a locked 120 FPS without ZStack size jumps.
            if isFloating {
                DynamicIslandShape(cornerRadius: spec.capsuleCornerRadius)
                    .fill(Color.black)
                    .overlay(
                        DynamicIslandRimShape(cornerRadius: spec.capsuleCornerRadius)
                            .stroke(spec.rimStrokeColor, lineWidth: 0.85)
                    )
                    .frame(
                        width: effectivePillSize.width,
                        height: effectivePillSize.height
                    )
            } else {
                NotchShape(
                    cornerRadius: spec.bottomCornerRadius,
                    topEarRadius: spec.topEarRadius
                )
                .fill(Color.black)
                .overlay(
                    NotchRimShape(
                        topEarRadius: spec.topEarRadius,
                        bottomCornerRadius: spec.bottomCornerRadius
                    )
                    .stroke(spec.rimStrokeColor, lineWidth: 0.85)
                )
                .frame(
                    width: effectivePillSize.width,
                    height: effectivePillSize.height
                )
            }

            // COMPACT LAYER: Small left & right icons beside the physical notch or inside floating capsule
            let isCompactLayerVisible = viewModel.hasActiveContent
                && !viewModel.isExpanded
                && !viewModel.isCompactWingsSwappingOut
                && !viewModel.isMenuBarDodging
                && (viewModel.displayedCompactActivity != nil || viewModel.isScreenLocked || viewModel.isLockScreenUnlocking)

            let shouldMountCompactWings = viewModel.isCompactWingsMounted
                || (!viewModel.isExpanded
                    && viewModel.isNotchVisible
                    && (viewModel.displayedCompactActivity != nil || viewModel.isScreenLocked || viewModel.isLockScreenUnlocking))

            if shouldMountCompactWings {
                CompactNotchWingsView(
                    viewModel: viewModel,
                    cutoutWidth: physicalCutoutWidth,
                    barHeight: isFloating ? effectivePillSize.height : (topCutoutClearance + NotchPositionCalculator.compactVerticalExtension),
                    isFloating: isFloating
                )
                .padding(.horizontal, isFloating ? 2.0 : NotchPositionCalculator.compactTopEarRadius)
                .frame(
                    width: isFloating ? effectivePillSize.width : NotchPositionCalculator.compactFrame(for: screen).width,
                    height: isFloating ? effectivePillSize.height : (topCutoutClearance + NotchPositionCalculator.compactVerticalExtension),
                    alignment: .center
                )
                .allowsHitTesting(!viewModel.isScreenLocked && !viewModel.isExpanded && viewModel.hasActiveContent && !viewModel.isMenuBarDodging)
                .environment(\.isNotchContentVisible, isCompactLayerVisible)
            }

            // EXPANDED LAYER: Full interactive card or alert banner below the camera cutout.
            let isExpandedLayerVisible = viewModel.isExpanded
                && (!viewModel.isMenuBarDodging || viewModel.isShowingOnboardingOrGreeting)

            if viewModel.isExpanded || viewModel.isExpandedContentMounted {
                NotchContentRouter(viewModel: viewModel)
                    .padding(.top, spec.expandedTopPadding)
                    .padding(.bottom, spec.expandedBottomPadding)
                    .padding(.horizontal, spec.expandedHorizontalPadding)
                    .frame(
                        width: viewModel.expandedContentSize.width,
                        height: viewModel.expandedContentSize.height,
                        alignment: spec.expandedContentAlignment
                    )
                    .scaleEffect(
                        x: viewModel.isExpanded ? 1.0 : collapsedContentScaleX,
                        y: viewModel.isExpanded ? 1.0 : collapsedContentScaleY,
                        anchor: .top
                    )
                    .offset(y: viewModel.isExpanded ? 0 : -10)
                    .opacity(isExpandedLayerVisible ? 1.0 : 0.0)
                    .allowsHitTesting(!viewModel.isScreenLocked && isExpandedLayerVisible)
                    .environment(\.isNotchContentVisible, isExpandedLayerVisible && !viewModel.isScreenLocked)
            }
        }
        .frame(
            width: effectivePillSize.width,
            height: effectivePillSize.height,
            alignment: (isFloating && (!viewModel.isExpanded || viewModel.displayedContent == .welcomeGreeting)) ? .center : .top
        )
    }

    private var mainNotchCard: some View {
        let spec = presentationSpec
        return Group {
            if isFloating {
                let capsule = DynamicIslandShape(cornerRadius: spec.capsuleCornerRadius)
                let shadowOpacity: Double = (viewModel.isExpanded && !viewModel.isMenuBarDodging)
                    ? 0.45
                    : (viewModel.hasActiveContent ? 0.28 : 0.0)
                mainNotchCardBody(spec: spec)
                    .clipShape(capsule)
                    .contentShape(capsule)
                    .shadow(
                        color: .black.opacity(shadowOpacity),
                        radius: shadowOpacity > 0 ? (viewModel.isExpanded ? 16 : 6) : 0,
                        x: 0,
                        y: viewModel.isExpanded ? 8 : 2
                    )
            } else {
                let notch = NotchShape(cornerRadius: spec.bottomCornerRadius, topEarRadius: spec.topEarRadius)
                let shadowOpacity: Double = (viewModel.isExpanded && (!viewModel.isMenuBarDodging || viewModel.isShowingOnboardingOrGreeting))
                    ? 0.42
                    : 0.0
                mainNotchCardBody(spec: spec)
                    .clipShape(notch)
                    .contentShape(notch)
                    .shadow(
                        color: .black.opacity(shadowOpacity),
                        radius: shadowOpacity > 0 ? 12 : 0,
                        x: 0,
                        y: 5
                    )
            }
        }
        // When the notch widget is dodging the menu bar it becomes fully
        // invisible (opacity 0, scale 0.35).  Without this modifier the SwiftUI
        // hit-test graph still intercepts clicks in that region even though the
        // NSWindow layer already has ignoresMouseEvents = true — adding this as
        // a second safety net removes any residual SwiftUI-level interception.
        .allowsHitTesting(!viewModel.isMenuBarDodging && !viewModel.isScreenTransferring)
        .simultaneousGesture(
            DragGesture(minimumDistance: 28)
                .onEnded { value in
                    guard viewModel.isExpanded else { return }
                    guard !viewModel.isInteractingWithControl && !viewModel.isHoveringSlider else { return }
                    guard !ControlCenterManager.shared.isBusyEditing else { return }
                    guard viewModel.canSwipeToSquareMenu || viewModel.displayedContent == .emptySquareMenu else { return }
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if abs(dx) > abs(dy) * 1.35 {
                        if dx < -48.0 && viewModel.canSwipeToSquareMenu {
                            viewModel.switchToSquareMenu(isUserGesture: true)
                        } else if dx > 48.0 && viewModel.displayedContent == .emptySquareMenu {
                            viewModel.restoreFromSquareMenu()
                        }
                    }
                }
        )
        .opacity(viewModel.isNotchVisible ? 1.0 : 0.0)
        .contextMenu {
            let drives = ExternalDriveManager.shared.mountedDrives
            if !drives.isEmpty {
                Button {
                    viewModel.toggleExternalDriveManager()
                } label: {
                    Label("Harici Sürücüler (⌥⇧E)", systemImage: "externaldrive.fill")
                }
                Divider()
                ForEach(drives) { drive in
                    Menu {
                        Button("Finder'da Aç") {
                            ExternalDriveManager.shared.openInFinder(drive: drive)
                        }
                        Button("Güvenle Çıkar") {
                            ExternalDriveManager.shared.eject(drive: drive)
                        }
                    } label: {
                        Label("\(drive.name) (\(drive.availableCapacityFormatted) boş)", systemImage: drive.driveType.iconName)
                    }
                }
                if drives.count > 1 {
                    Button("Tümünü Çıkar") {
                        ExternalDriveManager.shared.ejectAll()
                    }
                }
                Divider()
            }
            Button {
                viewModel.onOpenSettings?()
            } label: {
                Label("Ayarlar...", systemImage: "gearshape")
            }
        }
    }
}
