// NotchViewModel+WindowCoordination.swift
// DynamicNotch / Core / Notch
//
// Onboarding, welcome greeting, menu bar proximity dodge, multi-display hand-off,
// Mission Control suspension, global hide/show, and key focus coordination.

import SwiftUI
import AppKit

extension NotchViewModel {

    // MARK: - Onboarding Presentation

    func presentOnboarding(step: OnboardingStep) {
        setMenuBarDodging(false)
        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil

        activeOnboardingStep = step
        let content = NotchState.ContentType.onboarding(step)
        currentAlert = content

        if isExpanded {
            updateExpandedInPlace(to: content)
        } else {
            expandFromIdleOrCompact(for: content)
        }
    }

    func dismissOnboarding() {
        activeOnboardingStep = nil
        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil

        let screen = activeScreen
        let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size

        if let live = activeLiveActivity {
            // SÜREĞEN AKSİYON VARSA: 2-Aşamalı Apple Akışkan Geçişi (Retract & Bloom)
            windowController?.beginRetractTransition()

            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                self.isExpanded = false
                self.isCompactWingsSwappingOut = true
                self.pillSize = hiddenSize
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { [weak self] in
                guard let self else { return }
                self.currentAlert = nil
                self.dismissRightSatellite()
                self.dismissLeftSatellite()

                let mouseOverNotch = self.windowController?.isMouseOverPhysicalNotch() ?? false
                if !self.isScreenLocked && (self.isHovered || mouseOverNotch) {
                    self.isHovered = true
                    self.isCompactWingsSwappingOut = false
                    self.expandFromIdleOrCompact(for: live)
                } else {
                    let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
                    let targetSize = self.effectiveTargetSize(for: live, screen: screen)

                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        self.isNotchVisible = true
                        self.displayedCompactActivity = live
                        self.displayedContent = live
                        self.expandedContentSize = targetSize
                        self.state = .expanded(live)
                    }

                    self.windowController?.collapseToCompact()
                    self.unmountHiddenLayersImmediately()

                    withAnimation(SpringConfig.compactAppear) {
                        self.hasActiveContent = true
                        self.isExpanded = false
                        self.isCompactWingsSwappingOut = false
                        self.pillSize = compactSize
                    }
                }
            }
        } else if let next = priorityQueue.popNextAlert() {
            currentAlert = nil
            dismissRightSatellite()
            dismissLeftSatellite()
            presentAlert(next)
        } else {
            hideCompletely()
        }

        if hasStartedStage2Services {
            networkObserver.requestLocationAuthorizationIfNeeded()
        }
    }

    // MARK: - Welcome Greeting Presentation (1-Round App Launch Animation)

    func presentWelcomeGreeting() {
        setMenuBarDodging(false)
        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil
        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false

        let content = NotchState.ContentType.welcomeGreeting
        currentAlert = content

        if isExpanded {
            updateExpandedInPlace(to: content)
        } else {
            expandFromIdleOrCompact(for: content)
        }

        // Safety watchdog: if for any reason the view's 4.65s timer is interrupted, ensure greeting concludes cleanly
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.2) { [weak self] in
            guard let self else { return }
            if self.currentAlert == .welcomeGreeting || NotchOnboardingManager.shared.isGreetingActive {
                NotchOnboardingManager.shared.finishWelcomeGreeting()
            }
        }
    }

    func dismissWelcomeGreeting() {
        guard currentAlert == .welcomeGreeting || NotchOnboardingManager.shared.isGreetingActive else { return }
        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil

        let screen = activeScreen
        let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size

        if let live = activeLiveActivity {
            // SÜREĞEN AKSİYON VARSA: Kusursuz 2-Aşamalı Apple Akışkan Geçişi (Retract & Bloom)
            // Aşama 1 (0.26s): Boşalan welcome kartı ve sağdaki uydu orb'u fiziksel çentiğe çekilir (absorb)
            windowController?.beginRetractTransition()

            withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) {
                self.isExpanded = false
                self.isCompactWingsSwappingOut = true
                self.pillSize = hiddenSize
            }

            // Aşama 2 (0.26s sonra): Fiziksel kamera çentiğinden süreğen canlı etkinlik (müzik vb.) pürüzsüzce doğar
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { [weak self] in
                guard let self else { return }
                self.currentAlert = nil
                self.dismissRightSatellite()
                self.dismissLeftSatellite()

                let mouseOverNotch = self.windowController?.isMouseOverPhysicalNotch() ?? false
                if !self.isScreenLocked && (self.isHovered || mouseOverNotch) {
                    self.isHovered = true
                    self.isCompactWingsSwappingOut = false
                    self.expandFromIdleOrCompact(for: live)
                } else {
                    let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
                    let targetSize = self.effectiveTargetSize(for: live, screen: screen)

                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        self.isNotchVisible = true
                        self.displayedCompactActivity = live
                        self.displayedContent = live
                        self.expandedContentSize = targetSize
                        self.state = .expanded(live)
                    }

                    self.windowController?.collapseToCompact()
                    self.unmountHiddenLayersImmediately()

                    withAnimation(SpringConfig.compactAppear) {
                        self.hasActiveContent = true
                        self.isExpanded = false
                        self.isCompactWingsSwappingOut = false
                        self.pillSize = compactSize
                    }
                }
            }
        } else if let next = priorityQueue.popNextAlert() {
            currentAlert = nil
            dismissRightSatellite()
            dismissLeftSatellite()
            presentAlert(next)
        } else {
            currentAlert = nil
            hideCompletely()
        }
    }

    func dismiss() {
        wasShowingCameraMirrorBeforeMissionControl = false
        priorityQueue.clearAll()
        activeNowPlaying    = nil
        activeDownload      = nil
        activeTimerActivity = nil
        hideCompletely()
    }

    // MARK: - Menu Bar Proximity Dodge (Two-Sided Collision Avoidance)

    func setMenuBarDodging(_ dodging: Bool) {
        if dodging {
            menuBarUndodgeWorkItem?.cancel()
            menuBarUndodgeWorkItem = nil
            guard !isMenuBarDodging else { return }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                isMenuBarDodging = true
            }
        } else {
            guard isMenuBarDodging else { return }
            guard menuBarUndodgeWorkItem == nil else { return }
            // 180ms gentle settle before un-dodging to prevent jitter when scrubbing menus
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.menuBarUndodgeWorkItem = nil
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    self.isMenuBarDodging = false
                }
            }
            menuBarUndodgeWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
        }
    }

    // MARK: - Multi-Display Animated Hand-off

    func setScreenTransferring(_ transferring: Bool) {
        guard isScreenTransferring != transferring else { return }
        withAnimation(.spring(response: transferring ? 0.18 : 0.36, dampingFraction: transferring ? 0.90 : 0.78)) {
            self.isScreenTransferring = transferring
        }
    }

    func cancelHoverExitTimer() {
        hoverExitTimer?.cancel()
        hoverExitTimer = nil
    }

    /// Adapts pill size and geometry to the newly focused screen.
    func updateScreenGeometry(for screen: NSScreen) {
        if isExpanded {
            if let content = displayedContent ?? currentAlert ?? activeLiveActivity {
                let targetSize = effectiveTargetSize(for: content, screen: screen)
                self.expandedContentSize = targetSize
                self.pillSize = targetSize
            }
        } else {
            if hasActiveContent {
                let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
                withAnimation(SpringConfig.compactAppear) {
                    self.pillSize = compactSize
                }
            } else {
                let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size
                withAnimation(SpringConfig.compactAppear) {
                    self.pillSize = hiddenSize
                }
            }
        }
    }

    // MARK: - Mission Control Suspension (Closing Animation on Enter, Opening Animation on Exit)

    func onMissionControlEntered() {
        guard !isMissionControlSuspended else { return }
        wasShowingCameraMirrorBeforeMissionControl = isExpanded && (displayedContent == .cameraMirror || currentAlert == .cameraMirror)
        isMissionControlSuspended = true

        hoverExitTimer?.cancel()
        hoverExitTimer = nil
        dismissTimer?.cancel()
        dismissTimer = nil
        deferredPromotionWorkItem?.cancel()
        deferredPromotionWorkItem = nil

        isHovered = false
        isHoveringSlider = false
        isHoveringInteractiveScrollZone = false
        isInteractingWithControl = false
        contentBeforeSquareMenu = nil
        isShowingSpacesSubpanel = false

        // Animate closed into the physical cutout and completely deactivate while Mission Control is open.
        hideCompletely()
    }

    func onMissionControlExited() {
        guard isMissionControlSuspended else { return }
        isMissionControlSuspended = false
        let restoreCameraMirror = wasShowingCameraMirrorBeforeMissionControl
        wasShowingCameraMirrorBeforeMissionControl = false

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false

        guard isNotchEnabled && !isScreenLocked && !isNotchTemporarilyHidden else { return }

        // Ensure a clean starting state inside the physical cutout before playing the opening animation.
        let screen = activeScreen
        let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            hasActiveContent = false
            isExpanded = false
            isCompactWingsSwappingOut = false
            pillSize = hiddenSize
        }
        unmountHiddenLayersImmediately()

        if let step = activeOnboardingStep {
            presentOnboarding(step: step)
        } else if restoreCameraMirror {
            expandFromIdleOrCompact(for: .cameraMirror)
            CameraCaptureManager.shared.checkPermissionAndStart()
        } else if let active = activeLiveActivity {
            emergeCompactFromIdle(for: active)
        } else {
            // No active activity: stay completely hidden behind the physical cutout with zero phantom pill
            hideCompletely()
        }

        schedulePromotionOfDeferredAlerts()
    }

    // MARK: - Global Toggle Hide / Show (Option + Shift + H HotKey)

    func toggleHideNotch() {
        guard !isScreenLocked else { return }

        if isNotchTemporarilyHidden {
            // Unhide notch -> restore active live activity smoothly
            isNotchTemporarilyHidden = false
            if let active = activeLiveActivity {
                emergeCompactFromIdle(for: active)
            } else {
                // When unhiding the notch with no active activity running:
                // Briefly reveal the compact island as visual confirmation, then settle back into idle
                let screen = activeScreen
                let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
                isNotchVisible = true
                withAnimation(SpringConfig.compactAppear) {
                    hasActiveContent = true
                    pillSize = compactSize
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                    guard let self, self.activeLiveActivity == nil, !self.isExpanded else { return }
                    self.hideCompletely()
                }
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        } else {
            // Hide notch completely into the physical cutout
            wasShowingCameraMirrorBeforeMissionControl = false
            isNotchTemporarilyHidden = true
            hideCompletely()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        }
    }

    /// Delegates key window activation to the window controller for keyboard input modals.
    func setKeyFocus(_ enabled: Bool) {
        windowController?.setKeyFocus(enabled)
    }
}
