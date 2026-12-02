// NotchViewModel+Transitions.swift
// DynamicNotch / Core / Notch
//
// Hover handling, 2-phase & direct window/pill morphing transitions, auto-collapse policy,
// safe dismissal, and manual alert/timer dismissal.

import SwiftUI
import Combine
import AppKit

extension NotchViewModel {

    // MARK: - Mouse Hover Handling (Active ONLY when a LiveActivity or Alert is present)

    func setHovered(_ hovering: Bool) {
        guard isNotchEnabled && !isScreenLocked && !isNotchTemporarilyHidden && !isMissionControlSuspended else { return }

        hoverExitTimer?.cancel()
        hoverExitTimer = nil

        if hovering {
            // Guard against redundant re-entrant calls when already hovered and expanded
            if isHovered && isExpanded { return }
            isHovered = true
            // When hovering any active card or alert, pause/cancel the idle dismiss timer!
            dismissTimer?.cancel()
            dismissTimer = nil

            // ONBOARDING & GREETING SHIELD: Never override or alter onboarding/welcome greeting on hover entry
            if isShowingOnboardingOrGreeting {
                return
            }

            // If a 2-phase shrink-then-grow transition is currently in flight,
            // let Phase 1 finish shrinking into the notch and upgrade Phase 2 to expand!
            if pendingTransitionTarget != nil {
                pendingTransitionExpand = true
                if currentAlert != nil && !alertTriggeredWhileExpanded {
                    dismissTimer?.cancel()
                    dismissTimer = nil
                }
                return
            }

            if let alert = currentAlert {
                if !alertTriggeredWhileExpanded {
                    dismissTimer?.cancel()
                    dismissTimer = nil
                }
                if !isExpanded {
                    expandFromIdleOrCompact(for: alert)
                }
            } else if let live = activeLiveActivity {
                if !isExpanded {
                    expandFromIdleOrCompact(for: live)
                } else if displayedContent != .emptySquareMenu && displayedContent != .cameraMirror,
                          let visible = currentVisibleContent,
                          !visible.updatesInPlace(with: live, isExpanded: true) {
                    transitionThroughCutout(to: live, expand: true)
                }
            } else if !isExpanded {
                // IDLE HOVER: If nothing is active, hovering over the notch opens the Quick Action Menu!
                openSquareMenuFromIdle()
            }
        } else {
            isHovered = false

            // ONBOARDING & GREETING SHIELD: If onboarding or welcome greeting is active, NEVER collapse or dismiss on hover exit!
            // The user must explicitly press Next / Sürdür or Skip to proceed (or greeting finishes its round).
            if isShowingOnboardingOrGreeting {
                return
            }

            // If control or slider is currently being dragged, don't collapse on mouse leave
            if isInteractingWithControl || isHoveringSlider {
                return
            }

            // Quick Access Menu closes 1.0 second after cursor exit (unless actively customizing in Edit Mode)
            if let content = displayedContent, case .emptySquareMenu = content {
                if ControlCenterManager.shared.isBusyEditing ||
                   ControlCenterManager.shared.isMenuTracking ||
                   (windowController?.isPanelKeyWindow == true) {
                    return
                }
                let duration = content.idleInactivityDuration ?? 1.0
                scheduleAlertDismiss(duration: duration, for: content)
                return
            }

            // User requirement: "cursor da gelirse cursor çıktığından sonra 3 saniye sonrasında otomatik kapanmalı."
            // The moment cursor leaves an expanded interactive action card, start the 3.0-second auto-close timer immediately!
            // Camera Mirror stays open indefinitely until the user explicitly closes it.
            if let alert = currentAlert, alert.isInteractiveActionCard {
                if case .cameraMirror = alert { return }
                let duration = alert.idleInactivityDuration ?? 3.0
                scheduleAlertDismiss(duration: duration, for: alert)
                return
            }
            if let content = displayedContent, content.isInteractiveActionCard {
                if case .cameraMirror = content { return }
                let duration = content.idleInactivityDuration ?? 3.0
                scheduleAlertDismiss(duration: duration, for: content)
                return
            }

            hoverExitTimer = Just(())
                .delay(for: .milliseconds(280), scheduler: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    if self.isShowingOnboardingOrGreeting { return }
                    if self.shouldSuppressAutoCollapse {
                        self.isHovered = false
                        return
                    }
                    self.isHovered = false

                    if let target = self.pendingTransitionTarget {
                        if target.isAlert {
                            self.alertTriggeredWhileExpanded = false
                            self.pendingTransitionExpand = !target.prefersCompactPresentation
                            self.scheduleAlertDismiss(duration: 2.0, for: target)
                        } else {
                            self.pendingTransitionExpand = false
                        }
                        return
                    }

                    if self.displayedContent == .emptySquareMenu {
                        self.contentBeforeSquareMenu = nil
                        self.isShowingSpacesSubpanel = false
                        if self.activeLiveActivity != nil {
                            self.showCompactWings()
                        } else {
                            self.hideCompletely()
                        }
                        return
                    }

                    if VolumeHUDViewModel.shared.isAudioRouteExpanded {
                        VolumeHUDViewModel.shared.isAudioRouteExpanded = false
                        self.dismissCurrentAlert()
                        return
                    }

                    if NowPlayingViewModel.shared.isAudioRouteExpanded || NowPlayingViewModel.shared.isVolumeExpanded {
                        NowPlayingViewModel.shared.isAudioRouteExpanded = false
                        NowPlayingViewModel.shared.isVolumeExpanded = false
                        if self.activeLiveActivity != nil {
                            self.showCompactWings()
                        } else {
                            self.hideCompletely()
                        }
                        return
                    }

                    if let alert = self.currentAlert {
                        if case .onboarding = alert { return }
                        self.alertTriggeredWhileExpanded = false
                        if alert.isInteractiveActionCard {
                            // Do NOT collapse immediately on mouse exit! Grant a generous idle period or retain if active.
                            if !self.shouldSuppressAutoCollapse {
                                let duration = alert.idleInactivityDuration ?? 10.0
                                self.scheduleAlertDismiss(duration: duration, for: alert)
                            }
                            return
                        }
                        if alert.prefersCompactPresentation {
                            self.collapseAlertToCompactWings(alert)
                            self.scheduleAlertDismiss(duration: 2.0, for: alert)
                        } else {
                            self.scheduleAlertDismiss(duration: 1.5, for: alert)
                        }
                    } else if let content = self.displayedContent, content.isInteractiveActionCard {
                        if !self.shouldSuppressAutoCollapse {
                            let duration = content.idleInactivityDuration ?? 10.0
                            self.scheduleAlertDismiss(duration: duration, for: content)
                        }
                        return
                    } else if self.activeLiveActivity != nil {
                        self.showCompactWings()
                    } else {
                        self.hideCompletely()
                    }
                }
        }
    }

    // MARK: - Unified 2-Phase & Direct Window/Pill Transitions

    func effectiveTargetSize(for content: NotchState.ContentType, screen: NSScreen) -> CGSize {
        var targetSize = NotchSizeCalculator.dynamicSize(for: content, screen: screen)
        if widthMultiplier != 1.0 && !content.prefersCompactPresentation {
            let baseW = NotchPositionCalculator.compactFrame(for: screen).width + 20
            let maxW  = screen.frame.width * 0.60
            targetSize.width = min(maxW, max(baseW, ceil(targetSize.width * widthMultiplier)))
        }
        return targetSize
    }

    /// Universal 2-Phase Transition between any two distinct actions (`Action A -> Action B`):
    /// Phase 1 (0.26s): Smoothly shrinks the currently visible menu or compact wings AND the black
    ///                  notch background completely into the physical camera cutout (`hiddenSize`).
    /// Phase 2 (+0.26s): Atomically swaps the content while hidden inside the cutout and smoothly
    ///                   grows the new action into Expanded or Compact mode.
    func transitionThroughCutout(
        to targetContent: NotchState.ContentType,
        expand targetExpanded: Bool
    ) {
        if displayedContent == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil

        pendingTransitionTarget = targetContent
        pendingTransitionExpand = targetExpanded

        if targetContent.isLiveActivity, currentAlert?.isAlert == true {
            currentAlert = nil
        }

        let screen = activeScreen
        let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size

        windowController?.beginRetractTransition()

        // Phase 1: Shrink outgoing menu/wings + black background into the physical notch.
        // Outgoing `displayedContent`, `displayedCompactActivity`, and `expandedContentSize`
        // remain intact during Phase 1 so the outgoing view scales down cleanly without jumping.
        withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) {
            isExpanded                = false
            isCompactWingsSwappingOut = true
            pillSize                  = hiddenSize
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let nextContent = self.pendingTransitionTarget ?? self.currentAlert
            guard let nextContent else { return }
            let shouldExpand = self.pendingTransitionExpand
            self.pendingTransitionTarget = nil
            self.pendingTransitionExpand = false
            self.compactSwapWorkItem = nil

            let screen = activeScreen
            let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
            let targetSize  = self.effectiveTargetSize(for: nextContent, screen: screen)

            // Swap content and target frame while invisible inside `hiddenSize` (zero layout jump).
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if nextContent.isLiveActivity, self.currentAlert?.isAlert == true {
                    self.currentAlert = nil
                }
                self.isNotchVisible           = true
                self.displayedContent         = nextContent
                self.displayedCompactActivity = nextContent
                self.expandedContentSize      = targetSize
                self.state                    = .expanded(nextContent)
                self.isShowingSpacesSubpanel  = false
            }

            // Phase 2: Grow the new action out of the physical notch!
            let isOverPhysicalNotch = self.windowController?.isMouseOverPhysicalNotch() ?? false
            // Expansion must come from explicit intent only (caller asked for it, a hover arrived while
            // the transition was in flight, or the cursor really rests on the notch). The transition
            // grace window is NOT intent: it is granted by the retract phase itself and previously forced
            // background Live Activities to pop open and instantly collapse after a transient card closed.
            let finalExpand = (shouldExpand || (isOverPhysicalNotch && self.isHovered)) && !self.isScreenLocked
            if finalExpand {
                self.isHovered = true
                self.windowController?.expand(
                    to: targetSize,
                    preserveHoverRetention: true,
                    transitionGrace: 1.8
                )
                withAnimation(self.selectedExpandAnimation) {
                    self.hasActiveContent          = true
                    self.isExpanded                = true
                    self.isCompactWingsSwappingOut = false
                    self.pillSize                  = targetSize
                }
            } else {
                self.isHovered = isOverPhysicalNotch
                self.windowController?.collapseToCompact()
                self.unmountHiddenLayersImmediately()
                withAnimation(SpringConfig.compactAppear) {
                    self.hasActiveContent          = true
                    self.isExpanded                = false
                    self.isCompactWingsSwappingOut = false
                    self.pillSize                  = compactSize
                }
            }
        }

        compactSwapWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: work)
    }

    /// Expands the notch from Idle (`hiddenSize`) or from the SAME item's Compact Wings.
    func expandFromIdleOrCompact(for content: NotchState.ContentType) {
        if displayedContent == .cameraMirror && content != .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false

        let screen = activeScreen
        let targetSize = effectiveTargetSize(for: content, screen: screen)

        if content.isLiveActivity, currentAlert?.isAlert == true {
            currentAlert = nil
        }

        isHovered        = true
        isExpanded       = true
        hasActiveContent = true

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isNotchVisible           = true
            displayedCompactActivity = content
            displayedContent         = content
            expandedContentSize      = targetSize
            state                    = .expanded(content)
            isCompactWingsSwappingOut = false
        }

        windowController?.expand(
            to: targetSize,
            preserveHoverRetention: false,
            transitionGrace: 0.0
        )

        withAnimation(selectedExpandAnimation) {
            pillSize = targetSize
        }
    }

    /// Emerges compact wings directly from Idle (`hiddenSize`).
    func emergeCompactFromIdle(for content: NotchState.ContentType) {
        if displayedContent == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false

        let screen = activeScreen
        let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
        let targetSize  = effectiveTargetSize(for: content, screen: screen)

        // If cursor is already resting over the physical notch area, expand immediately!
        let mouseOverNotch = windowController?.isMouseOverPhysicalNotch() ?? false
        if !isScreenLocked && (isHovered || mouseOverNotch) {
            isHovered = true
            expandFromIdleOrCompact(for: content)
            return
        }

        if content.isLiveActivity, currentAlert?.isAlert == true {
            currentAlert = nil
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isNotchVisible            = true
            displayedCompactActivity  = content
            displayedContent          = content
            expandedContentSize       = targetSize
            state                     = .expanded(content)
            isCompactWingsSwappingOut = false
        }

        windowController?.collapseToCompact()

        withAnimation(SpringConfig.compactAppear) {
            hasActiveContent = true
            isExpanded       = false
            pillSize         = compactSize
        }
    }

    /// Updates the currently expanded card in-place when the same feature emits new data
    /// (e.g. volume steps, track progress, download progress).
    func updateExpandedInPlace(to content: NotchState.ContentType) {
        if content.isLiveActivity, currentAlert?.isAlert == true {
            currentAlert = nil
        }
        let screen = activeScreen
        let targetSize = effectiveTargetSize(for: content, screen: screen)

        windowController?.expand(
            to: targetSize,
            preserveHoverRetention: false,
            transitionGrace: 0.0
        )

        if !isNotchVisible { isNotchVisible = true }
        if displayedCompactActivity != content { displayedCompactActivity = content }
        if displayedContent != content { displayedContent = content }
        let targetState: NotchState = .expanded(content)
        if state != targetState { state = targetState }

        if expandedContentSize != targetSize || pillSize != targetSize {
            withAnimation(selectedExpandAnimation) {
                expandedContentSize = targetSize
                pillSize            = targetSize
            }
        }
    }

    /// Updates the currently visible compact wings in-place when the same feature emits new data.
    func updateCompactInPlace(to content: NotchState.ContentType) {
        if content.isLiveActivity, currentAlert?.isAlert == true {
            currentAlert = nil
        }
        let screen = activeScreen
        let compactSize = NotchPositionCalculator.compactFrame(for: screen).size
        let targetSize  = effectiveTargetSize(for: content, screen: screen)

        let wasExpanded = isExpanded

        windowController?.collapseToCompact()

        if !isNotchVisible { isNotchVisible = true }
        if displayedCompactActivity != content { displayedCompactActivity = content }
        if displayedContent != content { displayedContent = content }
        if expandedContentSize != targetSize { expandedContentSize = targetSize }
        if isCompactWingsSwappingOut { isCompactWingsSwappingOut = false }

        let targetState: NotchState = .expanded(content)
        if wasExpanded {
            withAnimation(selectedCollapseAnimation) {
                if state != targetState { state = targetState }
                if !hasActiveContent { hasActiveContent = true }
                if isExpanded { isExpanded = false }
                if pillSize != compactSize { pillSize = compactSize }
            }
        } else {
            if state != targetState { state = targetState }
            if !hasActiveContent { hasActiveContent = true }
            if isExpanded { isExpanded = false }
            if pillSize != compactSize { pillSize = compactSize }
        }
    }

    /// Collapses an expanded Compact-First Alert back to its own Compact Wings when the cursor leaves.
    private func collapseAlertToCompactWings(_ alert: NotchState.ContentType) {
        if displayedContent == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false

        let screen = activeScreen
        let compactSize = NotchPositionCalculator.compactFrame(for: screen).size

        windowController?.collapseToCompact()

        isNotchVisible            = true
        displayedCompactActivity  = alert
        isCompactWingsSwappingOut = false

        withAnimation(selectedCollapseAnimation) {
            state            = .expanded(alert)
            hasActiveContent = true
            isExpanded       = false
            pillSize         = compactSize
        }
    }

    /// Collapses an expanded LiveActivity back to its own Compact Wings when the cursor leaves.
    func showCompactWings() {
        defer { schedulePromotionOfDeferredAlerts() }
        isExplicitUtilitySession = false
        guard let live = activeLiveActivity else {
            hideCompletely()
            return
        }

        if let visible = currentVisibleContent,
           !visible.updatesInPlace(with: live, isExpanded: false) {
            transitionThroughCutout(to: live, expand: false)
            return
        }

        if displayedContent == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false
        dismissTimer?.cancel()
        dismissTimer = nil
        currentAlert = nil

        let screen = activeScreen
        let compactSize = NotchPositionCalculator.compactFrame(for: screen).size

        windowController?.collapseToCompact()

        isNotchVisible            = true
        displayedCompactActivity  = live
        isCompactWingsSwappingOut = false
        if displayedContent == nil || !isExpanded {
            displayedContent    = live
            expandedContentSize = effectiveTargetSize(for: live, screen: screen)
        }

        let anim = isExpanded ? selectedCollapseAnimation : SpringConfig.compactAppear

        withAnimation(anim) {
            state            = .expanded(live)
            hasActiveContent = true
            isExpanded       = false
            pillSize         = compactSize
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.hasActiveContent, !self.isExpanded else { return }
            self.isShowingSpacesSubpanel = false
            if let active = self.activeLiveActivity {
                self.displayedContent    = active
                self.expandedContentSize = self.effectiveTargetSize(for: active, screen: screen)
            }
        }
        cleanupWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: work)
    }

    /// State 1: Smoothly collapse into the physical notch and hide completely.
    func hideCompletely() {
        defer { schedulePromotionOfDeferredAlerts() }
        isExplicitUtilitySession = false
        if displayedContent == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        pendingTransitionTarget = nil
        pendingTransitionExpand = false
        alertTriggeredWhileExpanded = false
        VolumeHUDViewModel.shared.reset()
        dismissTimer?.cancel()
        dismissTimer = nil
        dismissLeftSatellite()
        dismissRightSatellite()
        currentAlert = nil
        isHovered    = false

        let screen = activeScreen
        let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size

        // Keep `displayedContent`, `displayedCompactActivity`, and `isNotchVisible = true`
        // alive while `pillSize` and the inner views smoothly animate into the hardware notch!
        withAnimation(selectedCollapseAnimation) {
            hasActiveContent          = false
            isExpanded                = false
            isCompactWingsSwappingOut = true
            pillSize                  = hiddenSize
        }

        windowController?.hideToIdle()

        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.hasActiveContent else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                self.isNotchVisible = false
            }
            self.unmountHiddenLayersImmediately()
            self.isCompactWingsSwappingOut = false
            self.state                     = .idle
            self.displayedContent          = nil
            self.displayedCompactActivity  = nil
            self.isShowingSpacesSubpanel   = false
        }
        cleanupWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: work)
    }

    func scheduleExpandedContentUnmount(delay: TimeInterval = 0.42) {
        expandedUnmountWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isExpanded else { return }
            self.expandedUnmountWorkItem = nil
            self.isExpandedContentMounted = false
        }
        expandedUnmountWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func scheduleCompactWingsUnmount(delay: TimeInterval = 0.42) {
        compactUnmountWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isExpanded else { return }
            self.compactUnmountWorkItem = nil
            self.isCompactWingsMounted = false
        }
        compactUnmountWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func unmountHiddenLayersImmediately() {
        if !isExpanded {
            expandedUnmountWorkItem?.cancel()
            expandedUnmountWorkItem = nil
            if isExpandedContentMounted {
                isExpandedContentMounted = false
            }
        }
        compactUnmountWorkItem?.cancel()
        compactUnmountWorkItem = nil
        if isCompactWingsMounted {
            isCompactWingsMounted = false
        }
    }

    // MARK: - Interactive Action Card Auto-Collapse Policy

    /// `true` while a persistent interactive utility card (Quick Action menu, Clipboard, Shelf,
    /// Notes, Camera Mirror, ...) is the visible content.
    var isInteractiveActionCardActive: Bool {
        displayedContent?.isInteractiveActionCard == true || currentAlert?.isInteractiveActionCard == true
    }

    /// `true` while the Clipboard history manager is the active card.
    var isClipboardActive: Bool {
        if case .clipboard = displayedContent { return true }
        if let alert = currentAlert, case .clipboard = alert { return true }
        return false
    }

    /// Whether leaving the card with the cursor must NOT collapse it right now
    /// (onboarding / permission prompts, active typing sessions, slider or drag interaction).
    var shouldSuppressAutoCollapse: Bool {
        if isShowingOnboardingOrGreeting { return true }
        if isInteractingWithControl || isHoveringSlider { return true }
        if displayedContent == .emptySquareMenu {
            if ControlCenterManager.shared.isBusyEditing || ControlCenterManager.shared.isMenuTracking { return true }
            if windowController?.isPanelKeyWindow == true { return true }
        }
        for content in [displayedContent, currentAlert].compactMap({ $0 }) {
            if content.isExemptFromAutoCollapse { return true }
            if content.isTextInputCard && windowController?.isPanelKeyWindow == true { return true }
        }
        return false
    }

    // MARK: - Safe Dismissal & Collapse (Apple Standards)

    /// Seamlessly collapses any expanded card, alert, or quick-action menu back to compact wings
    /// (if a LiveActivity is active) or hides it completely into the notch (idle state).
    func collapseToIdleOrCompact() {
        guard !isShowingOnboardingOrGreeting else { return }
        defer { schedulePromotionOfDeferredAlerts() }

        isExplicitUtilitySession = false
        hoverExitTimer?.cancel()
        hoverExitTimer = nil
        isHovered = false
        isHoveringSlider = false
        isHoveringInteractiveScrollZone = false
        isInteractingWithControl = false
        isAdjustingControlCenterSlider = false
        controlCenterSliderCooldownUntil = .distantPast
        isAdjustingNowPlayingVolume = false
        nowPlayingVolumeCooldownUntil = .distantPast
        contentBeforeSquareMenu = nil
        isShowingSpacesSubpanel = false
        ControlCenterManager.shared.exitEditMode()
        windowController?.setKeyFocus(false)
        VolumeHUDViewModel.shared.isAudioRouteExpanded = false
        NowPlayingViewModel.shared.isAudioRouteExpanded = false
        NowPlayingViewModel.shared.isVolumeExpanded = false

        if displayedContent == .cameraMirror || currentAlert == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        if activeLiveActivity != nil {
            showCompactWings()
        } else {
            hideCompletely()
        }
    }

    // MARK: - Manual Dismiss / Reset

    func cancelTimer() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        timerObserver.cancel()
        dismissTimer?.cancel()
        dismissTimer = nil
        pendingTransitionTarget = nil
        currentAlert = nil

        withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
            activeTimerActivity = nil
            if sortedLiveActivities.count < 2 {
                isLiveActivitySwapped = false
            }
        }

        if let nowPlaying = activeNowPlaying {
            processLiveActivity(nowPlaying)
        } else {
            hideCompletely()
        }
    }

    func dismissCurrentAlert() {
        guard currentAlert != nil || displayedContent != nil || displayedCompactActivity != nil else { return }
        if isShowingOnboardingOrGreeting { return }
        isExplicitUtilitySession = false

        let isInteractive = currentAlert?.isInteractiveActionCard == true || displayedContent?.isInteractiveActionCard == true
        if isInteractive {
            ControlCenterManager.shared.exitEditMode()
            windowController?.setKeyFocus(false)
            dismissTimer?.cancel()
            dismissTimer = nil
            withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                currentAlert = nil
            }
            isHovered = false
            if let live = activeLiveActivity {
                transitionThroughCutout(to: live, expand: false)
            } else {
                hideCompletely()
            }
            return
        }

        onAlertCompleted(force: true)
    }

    func clearOfflineNetworkAlerts(suppressHide: Bool = false) {
        let isOffline: (NotchState.ContentType) -> Bool = { content in
            switch content {
            case .noInternet, .wifiDisconnected:
                return true
            default:
                return false
            }
        }

        priorityQueue.removeAlerts(where: isOffline)

        if let left = leftSatelliteAlert, isOffline(left) {
            dismissLeftSatellite()
        }
        if let right = rightSatelliteAlert, isOffline(right) {
            dismissRightSatellite()
        }

        if let target = pendingTransitionTarget, isOffline(target) {
            compactSwapWorkItem?.cancel()
            compactSwapWorkItem = nil
            pendingTransitionTarget = nil
            isCompactWingsSwappingOut = false
        }

        let hasOfflineMain = (currentAlert.map(isOffline) == true)
            || (displayedContent.map(isOffline) == true)
            || (displayedCompactActivity.map(isOffline) == true)

        guard hasOfflineMain else { return }

        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil

        if suppressHide {
            if currentAlert.map(isOffline) == true {
                currentAlert = nil
            }
            return
        }

        if currentAlert != nil || displayedContent != nil {
            onAlertCompleted(force: true)
        } else {
            isHovered = false
            if let live = activeLiveActivity {
                transitionThroughCutout(to: live, expand: false)
            } else {
                hideCompletely()
            }
        }
    }

    func openNetworkSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.network") {
            if !NSWorkspace.shared.open(url) {
                if let fallback = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") {
                    NSWorkspace.shared.open(fallback)
                }
            }
        }
        dismissCurrentAlert()
    }
}
