// NotchWindowController+HoverAndDisplay.swift
// DynamicNotch / Core / Window
//
// Mouse hover tracking, multi-display fluid hand-off, hit-testing, and hover watchdog.

import AppKit
import SwiftUI

extension NotchWindowController {

    // MARK: - Mouse Hover & Active Display Tracking

    func setupMouseHoverMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseUp, .leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleTrackedMouseEvent(event)
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseUp, .leftMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleTrackedMouseEvent(event)
            }
            return event
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(
            matching: .keyDown
        ) { [weak self] event in
            guard let self = self, event.keyCode == 53 else { return event } // 53 = ESC
            if let vm = self.viewModel, vm.isExpanded, !vm.isShowingOnboardingOrGreeting {
                if vm.displayedContent == .emptySquareMenu {
                    if ControlCenterManager.shared.isCatalogPresented {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            ControlCenterManager.shared.isCatalogPresented = false
                        }
                        self.setKeyFocus(false)
                        return nil
                    } else if ControlCenterManager.shared.isEditMode {
                        ControlCenterManager.shared.exitEditMode()
                        self.setKeyFocus(false)
                        return nil
                    }
                }
                vm.collapseToIdleOrCompact()
                return nil
            }
            return event
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: .keyDown
        ) { [weak self] event in
            guard let self = self, event.keyCode == 53 else { return } // 53 = ESC
            MainActor.assumeIsolated {
                if let vm = self.viewModel, vm.isExpanded, !vm.isShowingOnboardingOrGreeting {
                    if vm.displayedContent == .emptySquareMenu {
                        if ControlCenterManager.shared.isCatalogPresented {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                ControlCenterManager.shared.isCatalogPresented = false
                            }
                            self.setKeyFocus(false)
                            return
                        } else if ControlCenterManager.shared.isEditMode {
                            ControlCenterManager.shared.exitEditMode()
                            self.setKeyFocus(false)
                            return
                        }
                    }
                    vm.collapseToIdleOrCompact()
                }
            }
        }

        scrollLocalMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.scrollWheel, .swipe]
        ) { [weak self] event in
            var shouldConsume = false
            MainActor.assumeIsolated {
                guard let self = self else { return }
                if self.handleMouseWheelOnHorizontalScrollView(event) {
                    shouldConsume = true
                    return
                }
                self.handleScrollOrSwipeEvent(event)
            }
            return shouldConsume ? nil : event
        }
    }

    func handleTrackedMouseEvent(_ event: NSEvent) {
        let mouseLoc = NSEvent.mouseLocation

        if isMissionControlPresenting {
            if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
            if isMouseInside {
                isMouseInside = false
                hoverRetentionSize = .zero
                viewModel?.setHovered(false)
            }
            return
        }

        checkScreenTransfer(for: mouseLoc, isClick: event.type == .leftMouseUp || event.type == .leftMouseDown)
        // Prevent false hover-exit collapse on the old screen while dwelling or transferring to a new display
        guard pendingScreenCandidate == nil, !isTransferringScreen else { return }

        // Microsecond fast exit for mouse movements outside the top notch/menu-bar strip while collapsed
        if event.type == .mouseMoved
            && !isWindowExpanded
            && !isMouseInside
            && !isWithinTransitionGrace
            && viewModel?.isExpanded != true
            && viewModel?.isMenuBarDodging != true
            && mouseLoc.y < ScreenHelper.cachedTargetFrame.maxY - 140.0
        {
            if idleHoverDwellWorkItem != nil {
                idleHoverDwellWorkItem?.cancel()
                idleHoverDwellWorkItem = nil
            }
            if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
            return
        }

        if isMissionControlActive() {
            if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
            if isMouseInside {
                isMouseInside = false
                hoverRetentionSize = .zero
                viewModel?.setHovered(false)
            }
            return
        }

        evaluateMouseHover(mouseLoc: mouseLoc, skipMissionControlCheck: true)

        if event.type == .leftMouseDown {
            if let vm = viewModel, vm.isExpanded && !vm.isShowingOnboardingOrGreeting {
                // Interactive utility cards exemption: Clicking outside into another window or document
                // (e.g. copying text in Safari, browsing files) must NEVER dismiss or collapse interactive utility panels.
                if vm.isInteractiveActionCardActive || vm.isClipboardActive {
                    return
                }

                if !vm.isInteractingWithControl && !vm.isHoveringSlider {
                    let screen = ScreenHelper.targetScreen
                    let clickHitRect = effectiveClickHitRect(for: screen)
                    if !clickHitRect.contains(mouseLoc) {
                        vm.isExplicitUtilitySession = false
                        vm.collapseToIdleOrCompact()
                        return
                    }
                }
            }
        }

        if event.type == .leftMouseUp {
            if let vm = viewModel, vm.isInteractingWithControl {
                vm.isInteractingWithControl = false
            }
        }
    }

    // MARK: - Smart Display Auto-Detection & Fluid Hand-off

    private func checkScreenTransfer(for mouseLoc: NSPoint, isClick: Bool) {
        // Do not interrupt while an animated hand-off is already in flight
        guard !isTransferringScreen else { return }

        // Do not transfer while user is dragging a control on the notch
        if isMouseInside && (NSEvent.pressedMouseButtons & 1) != 0 { return }

        // Fast path: cursor stays inside cached active screen bounds (zero NSScreen.screens IPC)
        if NSPointInRect(mouseLoc, ScreenHelper.cachedTargetFrame) {
            if pendingScreenCandidate != nil {
                screenTransferTimer?.invalidate()
                screenTransferTimer = nil
                pendingScreenCandidate = nil
            }
            return
        }

        guard let screenUnderCursor = ScreenHelper.screen(containing: mouseLoc) else { return }
        let currentTargetScreen = ScreenHelper.targetScreen

        guard screenUnderCursor != currentTargetScreen else {
            if pendingScreenCandidate != nil {
                screenTransferTimer?.invalidate()
                screenTransferTimer = nil
                pendingScreenCandidate = nil
            }
            return
        }

        // If the user clicked on the new display, transfer immediately without dwell lag!
        if isClick {
            screenTransferTimer?.invalidate()
            screenTransferTimer = nil
            pendingScreenCandidate = nil
            viewModel?.cancelHoverExitTimer()
            executeScreenTransfer(to: screenUnderCursor)
            return
        }

        // Otherwise apply Apple-grade 200ms dwell/hysteresis protection:
        // prevents unwanted flickering when cursor merely brushes a screen edge.
        if pendingScreenCandidate != screenUnderCursor {
            screenTransferTimer?.invalidate()
            pendingScreenCandidate = screenUnderCursor
            viewModel?.cancelHoverExitTimer()
            screenTransferTimer = Timer.scheduledTimer(withTimeInterval: 0.20, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self = self, let target = self.pendingScreenCandidate else { return }
                    self.pendingScreenCandidate = nil
                    self.executeScreenTransfer(to: target)
                }
            }
        }
    }

    private func executeScreenTransfer(to newScreen: NSScreen) {
        guard newScreen != ScreenHelper.targetScreen, !isTransferringScreen else { return }
        isTransferringScreen = true
        pendingScreenCandidate = nil
        screenTransferTimer?.invalidate()
        screenTransferTimer = nil
        viewModel?.cancelHoverExitTimer()

        // Phase 1: Dematerialize (Smoothly scale down and fade out on current screen)
        viewModel?.setScreenTransferring(true)

        // Phase 2: Silent Relocation while invisible (150ms)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self else { return }

            // 1. Commit new target screen
            ScreenHelper.updateTargetScreen(newScreen)

            // 2. Move NSWindow canvas frame silently to new display's coordinate space
            let canvasFrame = NotchPositionCalculator.fixedCanvasFrame(for: newScreen)
            self.window.setFrame(canvasFrame, display: false)
            if self.isWindowOrderedIn || self.isInteractive || self.isScreenLocked || self.viewModel?.isNotchVisible == true {
                self.orderOutWorkItem?.cancel()
                self.orderOutWorkItem = nil
                self.window.orderFrontRegardless()
                self.pinWindowAcrossDesktops()
                self.isWindowOrderedIn = true
            }

            // 3. Update active pill size for the new display form-factor
            if !self.isInteractive {
                self.activePillSize = NotchPositionCalculator.hiddenFrame(for: newScreen).size
            } else if !self.isWindowExpanded {
                self.activePillSize = NotchPositionCalculator.compactFrame(for: newScreen).size
            } else if let content = self.viewModel?.displayedContent ?? self.viewModel?.currentAlert ?? self.viewModel?.activeLiveActivity {
                let targetSize = self.viewModel?.effectiveTargetSize(for: content, screen: newScreen) ?? self.activePillSize
                self.activePillSize = targetSize
                self.hoverRetentionSize = targetSize
            }
            self.viewModel?.updateScreenGeometry(for: newScreen)

            // Phase 3: Materialize (Fluid Apple spring entrance on the new screen)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                guard let self = self else { return }
                self.viewModel?.setScreenTransferring(false)
                self.isTransferringScreen = false
                self.evaluateMouseHover()
            }
        }
    }

    // MARK: - Hit-Testing & Hover Evaluation

    func isMouseWithinExpandedRect(of size: CGSize) -> Bool {
        let screen = ScreenHelper.targetScreen
        let mouseLoc = NSEvent.mouseLocation
        let envelopeSize = CGSize(
            width: max(size.width, hoverRetentionSize.width),
            height: max(size.height, hoverRetentionSize.height)
        )
        let rect = NotchPositionCalculator.expandedFrame(size: envelopeSize, screen: screen)
            .insetBy(dx: -18, dy: -18)
        return rect.contains(mouseLoc)
    }

    /// Checks whether the mouse cursor is currently resting over the physical notch
    /// or compact wings area (top ~38pt of the screen, horizontally centered).
    func isMouseOverPhysicalNotch() -> Bool {
        let screen = ScreenHelper.targetScreen
        let mouseLoc = NSEvent.mouseLocation

        if NotchPositionCalculator.isFloatingCapsule(for: screen) {
            let frame = isInteractive
                ? NotchPositionCalculator.compactFrame(for: screen)
                : NotchPositionCalculator.hiddenFrame(for: screen)
            return frame.insetBy(dx: -2, dy: -2).contains(mouseLoc)
        }

        // 1. Check compact frame directly with 2pt border touch allowance
        if isInteractive {
            let compactFrame = NotchPositionCalculator.compactFrame(for: screen)
            if compactFrame.insetBy(dx: -2, dy: -2).contains(mouseLoc) {
                return true
            }
        }

        // 2. Direct physical cutout bounds check (top of the screen, horizontally centered)
        let cutoutW = NotchPositionCalculator.notchBaseWidth(for: screen)
        let cutoutH = NotchPositionCalculator.effectiveNotchHeight(for: screen)
        let cutoutX = (screen.frame.width - cutoutW) / 2.0 + screen.frame.origin.x
        let cutoutY = screen.frame.maxY - cutoutH
        let cutoutRect = NSRect(x: cutoutX, y: cutoutY, width: cutoutW, height: cutoutH)
        return cutoutRect.insetBy(dx: -2, dy: -2).contains(mouseLoc)
    }

    /// Computes the exact screen bounding rect for hit-testing and outside-click dismissal,
    /// taking into account satellite orbs and expanded margins.
    func effectiveClickHitRect(for screen: NSScreen) -> NSRect {
        let effectiveSize: CGSize
        if isWindowExpanded {
            effectiveSize = CGSize(
                width: max(activePillSize.width, max(viewModel?.pillSize.width ?? 0, viewModel?.expandedContentSize.width ?? 0)),
                height: max(activePillSize.height, max(viewModel?.pillSize.height ?? 0, viewModel?.expandedContentSize.height ?? 0))
            )
        } else {
            effectiveSize = activePillSize
        }

        let pillScreenRect = NotchPositionCalculator.expandedFrame(
            size: effectiveSize,
            screen: screen
        )
        // Küçültülmüş (compact) modda: tam sınır (sınır çizgisi kalınlığı için 2pt pay), imleç sınıra değer değmez büyüme tetiklenir.
        // Genişletilmiş (expanded) modda: kenarlardaki kontrollerde tıklama stabilitesi için hafif güvenlik payı (10pt).
        var clickHitRect = isWindowExpanded ? pillScreenRect.insetBy(dx: -10, dy: -10) : pillScreenRect.insetBy(dx: -2, dy: -2)
        if viewModel?.hasSecondaryLiveActivity == true {
            clickHitRect.size.width += (SatelliteOrbView.diameter + (isWindowExpanded ? 10.0 : NotchPositionCalculator.orbGap))
        }
        if viewModel?.hasLeftSatelliteOrb == true {
            let offset = SatelliteOrbView.diameter + (isWindowExpanded ? 10.0 : NotchPositionCalculator.orbGap)
            clickHitRect.origin.x -= offset
            clickHitRect.size.width += offset
        }
        return clickHitRect
    }

    func evaluateMouseHover(mouseLoc providedMouseLoc: NSPoint? = nil, skipMissionControlCheck: Bool = false) {
        if isScreenLocked || (skipMissionControlCheck ? isMissionControlPresenting : isMissionControlActive()) {
            if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
            if isMouseInside {
                isMouseInside = false
                hoverRetentionSize = .zero
                self.viewModel?.setHovered(false)
            }
            return
        }

        let mouseLoc = providedMouseLoc ?? NSEvent.mouseLocation

        if !isInteractive {
            if !window.ignoresMouseEvents {
                window.ignoresMouseEvents = true
            }
            guard let vm = viewModel, vm.isNotchEnabled, !vm.isNotchTemporarilyHidden else {
                idleHoverDwellWorkItem?.cancel()
                idleHoverDwellWorkItem = nil
                return
            }
            if !isMouseInside {
                let targetScreen = ScreenHelper.targetScreen
                if mouseLoc.y < targetScreen.frame.maxY - 110.0 {
                    idleHoverDwellWorkItem?.cancel()
                    idleHoverDwellWorkItem = nil
                    return
                }
            }
            let overNotch = isMouseOverPhysicalNotch()

            if overNotch {
                if idleHoverDwellWorkItem == nil && !isMouseInside {
                    let workItem = DispatchWorkItem { [weak self] in
                        guard let self = self, !self.isInteractive, self.isMouseOverPhysicalNotch() else { return }
                        self.isMouseInside = true
                        self.viewModel?.setHovered(true)
                    }
                    idleHoverDwellWorkItem = workItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
                }
            } else {
                idleHoverDwellWorkItem?.cancel()
                idleHoverDwellWorkItem = nil
                if isMouseInside {
                    isMouseInside = false
                    vm.setHovered(false)
                }
            }
            return
        }
        let screen = ScreenHelper.targetScreen

        // Keep hover and hit-testing active while the user is dragging or interacting with controls (e.g. scribble canvas, volume slider, satellite orb)
        if (NSEvent.pressedMouseButtons & 1) != 0 || viewModel?.isInteractingWithControl == true {
            let clickHitRect = effectiveClickHitRect(for: screen)
            if clickHitRect.insetBy(dx: -40, dy: -40).contains(mouseLoc) {
                window.ignoresMouseEvents = false
                return
            }
        }

        let clickHitRect = effectiveClickHitRect(for: screen)
        let insideClickRect = clickHitRect.contains(mouseLoc)

        // Unified Spatial Hover Evaluation:
        // 1. Direct hit on current card bounds
        // 2. OR cursor in transit corridor during an inter-card grace period
        let hoverInside: Bool
        if insideClickRect {
            hoverInside = true
            // Entered the new card: transition corridor has fulfilled its purpose!
            if isWithinTransitionGrace {
                transitionGraceDeadline = .distantPast
                hoverRetentionSize = .zero
            }
        } else if isWithinTransitionGrace && hoverRetentionSize != .zero {
            let expandedWidth  = viewModel?.isExpanded == true ? max(viewModel?.pillSize.width ?? 0, viewModel?.expandedContentSize.width ?? 0) : 0
            let expandedHeight = viewModel?.isExpanded == true ? max(viewModel?.pillSize.height ?? 0, viewModel?.expandedContentSize.height ?? 0) : 0
            let retentionEnvelope = CGSize(
                width: max(max(activePillSize.width, hoverRetentionSize.width), expandedWidth),
                height: max(max(activePillSize.height, hoverRetentionSize.height), expandedHeight)
            )
            var retentionRect = NotchPositionCalculator.expandedFrame(
                size: retentionEnvelope,
                screen: screen
            ).insetBy(dx: -20, dy: -20)
            if viewModel?.hasSecondaryLiveActivity == true {
                retentionRect.size.width += (SatelliteOrbView.diameter + 20.0)
            }
            if viewModel?.hasLeftSatelliteOrb == true {
                retentionRect.origin.x -= (SatelliteOrbView.diameter + 20.0)
                retentionRect.size.width += (SatelliteOrbView.diameter + 20.0)
            }
            hoverInside = retentionRect.contains(mouseLoc)
            if !hoverInside {
                // Deliberately moved outside even the corridor -> clear grace immediately
                transitionGraceDeadline = .distantPast
                hoverRetentionSize = .zero
            }
        } else {
            hoverInside = false
            hoverRetentionSize = .zero
        }

        if window.ignoresMouseEvents != !hoverInside {
            window.ignoresMouseEvents = !hoverInside
        }

        // State Sanitizer: If the cursor has exited, clear stale slider hover!
        if !hoverInside && self.viewModel?.isHoveringSlider == true {
            self.viewModel?.isHoveringSlider = false
        }

        // Dynamic Proximity Dodge for macOS Menu Bar:
        // When in floating capsule mode, DynamicNotch floats detached below the menu bar,
        // so menu bar dodging is not needed (menu bar is 100% click-through).
        let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
        if !isFloating {
            // NEVER dodge menu bar during Onboarding or Welcome Greeting!
            // The modal greeting/onboarding must always be 100% visible and centered.
            if viewModel?.isShowingOnboardingOrGreeting == true {
                viewModel?.setMenuBarDodging(false)
            } else {
                let menuBarHeight = NotchPositionCalculator.effectiveNotchHeight(for: screen)
                let menuBarBottomY = screen.frame.maxY - menuBarHeight
                let isAtTopMenuBarHeight = mouseLoc.y >= (menuBarBottomY - 2.0)

                let isOverSystemMenuBar: Bool
                if viewModel?.isExpanded == true {
                    // When expanded, the notch is an active, open interactive overlay.
                    // It must never dodge or disappear when expanded!
                    isOverSystemMenuBar = false
                } else {
                    // In compact mode: wings sit at menu bar height beside the camera cutout.
                    // Any cursor movement at menu bar height outside the compact frame (wings + notch)
                    // must dodge so system menu bar items remain clickable.
                    let compactW     = NotchPositionCalculator.compactFrame(for: screen).width
                    let notchCenterX = screen.frame.midX
                    let dodgeLeft    = notchCenterX - (compactW / 2.0) - 4.0
                    let dodgeRight   = notchCenterX + (compactW / 2.0) + 4.0

                    let isOutsideLeft  = mouseLoc.x < dodgeLeft
                    let isOutsideRight = mouseLoc.x > dodgeRight
                    isOverSystemMenuBar = isAtTopMenuBarHeight && (isOutsideLeft || isOutsideRight)
                }

                if isOverSystemMenuBar {
                    if !window.ignoresMouseEvents {
                        window.ignoresMouseEvents = true
                    }
                    viewModel?.setMenuBarDodging(true)
                    if isMouseInside {
                        isMouseInside = false
                        hoverRetentionSize = .zero
                        self.viewModel?.setHovered(false)
                    }
                    return
                } else {
                    viewModel?.setMenuBarDodging(false)
                }
            }
        } else {
            viewModel?.setMenuBarDodging(false)
        }

        let shouldNotify = (hoverInside != isMouseInside) || (hoverInside != (viewModel?.isHovered ?? false))
        guard shouldNotify else {
            if hoverInside { hasEnteredInteractiveCard = true }
            if viewModel?.isExpanded == true {
                startExpandedWatchdog()
            }
            return
        }
        isMouseInside = hoverInside
        if hoverInside { hasEnteredInteractiveCard = true }
        if viewModel?.isExpanded == true {
            startExpandedWatchdog()
        }

        self.viewModel?.setHovered(hoverInside)
    }

    // MARK: - Expanded Hover Watchdog (Guarantees auto-collapse even when WindowServer drops global mouseMoved events)

    func startExpandedWatchdog() {
        guard expandedWatchdogTimer == nil else { return }
        guard let vm = viewModel,
              vm.isExpanded,
              !vm.isShowingOnboardingOrGreeting,
              !vm.isInteractiveActionCardActive,
              (vm.displayedContent == .emptySquareMenu || (vm.activeLiveActivity != nil && vm.currentAlert == nil)) else {
            return
        }
        let timer = Timer(timeInterval: 0.28, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            MainActor.assumeIsolated {
                guard let vm = self.viewModel,
                      vm.isExpanded,
                      !vm.isShowingOnboardingOrGreeting,
                      !vm.isInteractiveActionCardActive else {
                    self.stopExpandedWatchdog()
                    return
                }

                // If user is actively typing, drawing, or interacting with a slider, suppress watchdog collapse
                if vm.shouldSuppressAutoCollapse {
                    self.interactiveOutsideSince = nil
                    return
                }

                if vm.displayedContent == .emptySquareMenu {
                    self.evaluateSquareMenuFallback(vm: vm)
                    return
                }
                self.interactiveOutsideSince = nil

                // The hover watchdog strictly applies only to hover-expanded Live Activities (e.g. music/timer expanded on hover)
                guard vm.activeLiveActivity != nil && vm.currentAlert == nil else {
                    self.stopExpandedWatchdog()
                    return
                }

                let mouseLoc = NSEvent.mouseLocation
                let screen = ScreenHelper.targetScreen

                let clickHitRect = self.effectiveClickHitRect(for: screen)
                let isInsideCard = clickHitRect.contains(mouseLoc)

                let isInsideCorridor: Bool
                if self.isWithinTransitionGrace && self.hoverRetentionSize != .zero {
                    let expandedWidth  = max(vm.pillSize.width, vm.expandedContentSize.width)
                    let expandedHeight = max(vm.pillSize.height, vm.expandedContentSize.height)
                    let retentionEnvelope = CGSize(
                        width: max(max(self.activePillSize.width, self.hoverRetentionSize.width), expandedWidth),
                        height: max(max(self.activePillSize.height, self.hoverRetentionSize.height), expandedHeight)
                    )
                    var retentionRect = NotchPositionCalculator.expandedFrame(
                        size: retentionEnvelope,
                        screen: screen
                    ).insetBy(dx: -20, dy: -20)
                    if vm.hasSecondaryLiveActivity {
                        retentionRect.size.width += (SatelliteOrbView.diameter + 20.0)
                    }
                    if vm.hasLeftSatelliteOrb {
                        retentionRect.origin.x -= (SatelliteOrbView.diameter + 20.0)
                        retentionRect.size.width += (SatelliteOrbView.diameter + 20.0)
                    }
                    isInsideCorridor = retentionRect.contains(mouseLoc)
                } else {
                    isInsideCorridor = false
                }

                if !isInsideCard && !isInsideCorridor {
                    if vm.isHoveringSlider {
                        vm.isHoveringSlider = false
                    }
                    self.isMouseInside = false
                    self.hoverRetentionSize = .zero
                    self.transitionGraceDeadline = .distantPast
                    self.window.ignoresMouseEvents = true
                    vm.collapseToIdleOrCompact()
                    self.stopExpandedWatchdog()
                }
            }
        }
        timer.tolerance = 0.08
        RunLoop.current.add(timer, forMode: .common)
        expandedWatchdogTimer = timer
    }

    func stopExpandedWatchdog() {
        expandedWatchdogTimer?.invalidate()
        expandedWatchdogTimer = nil
        interactiveOutsideSince = nil
    }

    /// Whether the notch panel currently owns keyboard focus (active typing session).
    var isPanelKeyWindow: Bool {
        window?.isKeyWindow == true
    }

    /// Fallback auto-collapse for Quick Action radial menu (emptySquareMenu) when cursor leaves the dial.
    private func evaluateSquareMenuFallback(vm: NotchViewModel) {
        guard !isTransferringScreen,
              pendingScreenCandidate == nil,
              !isMissionControlActive(),
              !isWithinTransitionGrace,
              (NSEvent.pressedMouseButtons & 1) == 0,
              !vm.shouldSuppressAutoCollapse,
              vm.pendingTransitionTarget == nil else {
            interactiveOutsideSince = nil
            return
        }

        let mouseLoc = NSEvent.mouseLocation
        let screen = ScreenHelper.targetScreen
        if effectiveClickHitRect(for: screen).contains(mouseLoc) {
            interactiveOutsideSince = nil
            return
        }

        let now = Date()
        guard let since = interactiveOutsideSince else {
            interactiveOutsideSince = now
            return
        }
        let timeout = vm.displayedContent?.idleInactivityDuration ?? 1.0
        if now.timeIntervalSince(since) >= timeout {
            interactiveOutsideSince = nil
            isMouseInside = false
            hoverRetentionSize = .zero
            transitionGraceDeadline = .distantPast
            window.ignoresMouseEvents = true
            vm.collapseToIdleOrCompact()
            stopExpandedWatchdog()
        }
    }
}
