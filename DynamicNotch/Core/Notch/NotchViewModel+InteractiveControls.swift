// NotchViewModel+InteractiveControls.swift
// DynamicNotch / Core / Notch
//
// Interactive Volume/Brightness/Keyboard controls, Lyrics & Audio Route drawers,
// slider interaction suppression, and Quick Action Square Menu swipe navigation.

import SwiftUI
import AppKit

extension NotchViewModel {

    // MARK: - Interactive Volume Control from Expanded HUD

    private func shouldPublishHUDFloatChange(
        from current: NotchState.ContentType?,
        to updated: NotchState.ContentType,
        newValue: Float
    ) -> Bool {
        guard current != updated else { return false }
        if newValue <= 0.005 || newValue >= 0.995 { return true }
        switch (current, updated) {
        case (.volumeChange(let prev), .volumeChange):
            return abs(prev - newValue) >= 0.01
        case (.brightnessChange(let prev), .brightnessChange):
            return abs(prev - newValue) >= 0.01
        case (.keyboardBrightnessChange(let prev), .keyboardBrightnessChange):
            return abs(prev - newValue) >= 0.01
        default:
            return true
        }
    }

    private func applyHUDUpdate(_ updated: NotchState.ContentType, value: Float, updateStateIfCollapsed: Bool = true) {
        guard shouldPublishHUDFloatChange(from: currentAlert, to: updated, newValue: value) else { return }
        if currentAlert != updated { currentAlert = updated }
        if displayedContent != updated { displayedContent = updated }
        if displayedCompactActivity != updated { displayedCompactActivity = updated }
        let targetState: NotchState = .expanded(updated)
        if (updateStateIfCollapsed || isExpanded) && state != targetState {
            state = targetState
        }
    }

    func setVolumeFromHUD(_ newVolume: Float) {
        let clamped = min(max(newVolume, 0.0), 1.0)
        volumeObserver.setVolume(clamped)

        let updated: NotchState.ContentType = .volumeChange(clamped)
        applyHUDUpdate(updated, value: clamped)

        if alertTriggeredWhileExpanded || !isHovered {
            scheduleAlertDismiss(duration: 2.2, for: updated)
        }
    }

    func toggleMuteFromHUD() {
        volumeObserver.toggleMute()
        let isMuted = volumeObserver.isMuted
        let updated: NotchState.ContentType = isMuted ? .muted(true) : .volumeChange(volumeObserver.volume)

        VolumeHUDViewModel.shared.isAudioRouteExpanded = false

        let screen = activeScreen
        let targetSize = effectiveTargetSize(for: updated, screen: screen)

        if currentAlert != updated { currentAlert = updated }
        if displayedContent != updated { displayedContent = updated }
        if displayedCompactActivity != updated { displayedCompactActivity = updated }
        let targetState: NotchState = .expanded(updated)
        if state != targetState { state = targetState }
        if !hasActiveContent { hasActiveContent = true }
        if !isNotchVisible { isNotchVisible = true }

        withAnimation(selectedExpandAnimation) {
            expandedContentSize = targetSize
            pillSize            = targetSize
        }

        windowController?.expand(
            to: targetSize,
            preserveHoverRetention: true,
            transitionGrace: 1.8
        )

        scheduleAlertDismiss(duration: 2.2, for: updated)
    }

    // MARK: - Interactive Brightness Control from Expanded HUD

    func setBrightnessFromHUD(_ newBrightness: Float) {
        let clamped = min(max(newBrightness, 0.0), 1.0)
        brightnessObserver.setBrightness(clamped)

        let updated: NotchState.ContentType = .brightnessChange(clamped)
        applyHUDUpdate(updated, value: clamped)

        if alertTriggeredWhileExpanded || !isHovered {
            scheduleAlertDismiss(duration: 2.2, for: updated)
        }
    }

    // MARK: - Interactive Keyboard Brightness Control from Expanded HUD & HotKeys

    func setKeyboardBrightness(_ newBrightness: Float) {
        let clamped = min(max(newBrightness, 0.0), 1.0)
        keyboardBrightnessObserver.setBrightness(clamped)
        handleAlertIncoming(.keyboardBrightnessChange(clamped))
    }

    func setKeyboardBrightnessFromHUD(_ newBrightness: Float) {
        let clamped = min(max(newBrightness, 0.0), 1.0)
        keyboardBrightnessObserver.setBrightness(clamped)

        let updated: NotchState.ContentType = .keyboardBrightnessChange(clamped)
        applyHUDUpdate(updated, value: clamped, updateStateIfCollapsed: false)

        if alertTriggeredWhileExpanded || !isHovered {
            scheduleAlertDismiss(duration: 2.2, for: updated)
        }
    }

    func stepKeyboardBrightnessUp(fine: Bool = false) {
        keyboardBrightnessObserver.stepUp(fine: fine)
        let current = keyboardBrightnessObserver.brightness
        handleAlertIncoming(.keyboardBrightnessChange(current))
    }

    func stepKeyboardBrightnessDown(fine: Bool = false) {
        keyboardBrightnessObserver.stepDown(fine: fine)
        let current = keyboardBrightnessObserver.brightness
        handleAlertIncoming(.keyboardBrightnessChange(current))
    }

    // MARK: - Synchronized Lyrics & Audio Route Toggles (Atomic Coordinated Springs)

    func toggleNowPlayingLyrics() {
        guard isExpanded, case .nowPlaying = displayedContent, let active = activeNowPlaying else { return }
        let screen = activeScreen

        withAnimation(selectedExpandAnimation) {
            if NowPlayingViewModel.shared.isAudioRouteExpanded {
                NowPlayingViewModel.shared.isAudioRouteExpanded = false
            }
            if NowPlayingViewModel.shared.isVolumeExpanded {
                NowPlayingViewModel.shared.isVolumeExpanded = false
            }
            NowPlayingViewModel.shared.isLyricsExpanded.toggle()
            let targetSize = effectiveTargetSize(for: active, screen: screen)
            expandedContentSize = targetSize
            pillSize            = targetSize
        }

        windowController?.expand(
            to: pillSize,
            preserveHoverRetention: true
        )
    }

    func toggleNowPlayingAudioRoute() {
        guard isExpanded, case .nowPlaying = displayedContent, let active = activeNowPlaying else { return }
        let screen = activeScreen

        withAnimation(selectedExpandAnimation) {
            if NowPlayingViewModel.shared.isLyricsExpanded {
                NowPlayingViewModel.shared.isLyricsExpanded = false
            }
            if NowPlayingViewModel.shared.isVolumeExpanded {
                NowPlayingViewModel.shared.isVolumeExpanded = false
            }
            NowPlayingViewModel.shared.isAudioRouteExpanded.toggle()
            let targetSize = effectiveTargetSize(for: active, screen: screen)
            expandedContentSize = targetSize
            pillSize            = targetSize
        }

        windowController?.expand(
            to: pillSize,
            preserveHoverRetention: true
        )
    }

    func toggleNowPlayingVolume() {
        guard isExpanded, case .nowPlaying = displayedContent, let active = activeNowPlaying else { return }
        let screen = activeScreen

        withAnimation(selectedExpandAnimation) {
            if NowPlayingViewModel.shared.isLyricsExpanded {
                NowPlayingViewModel.shared.isLyricsExpanded = false
            }
            if NowPlayingViewModel.shared.isAudioRouteExpanded {
                NowPlayingViewModel.shared.isAudioRouteExpanded = false
            }
            NowPlayingViewModel.shared.isVolumeExpanded.toggle()
            let targetSize = effectiveTargetSize(for: active, screen: screen)
            expandedContentSize = targetSize
            pillSize            = targetSize
        }

        windowController?.expand(
            to: pillSize,
            preserveHoverRetention: true
        )
    }

    func openAudioRoutePicker() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        let alert = NotchState.ContentType.volumeChange(volumeObserver.volume)
        if VolumeHUDViewModel.shared.isAudioRouteExpanded && displayedContent == alert {
            performToggleVolumeAudioRoute(alert: alert)
        } else {
            VolumeHUDViewModel.shared.isAudioRouteExpanded = false
            performToggleVolumeAudioRoute(alert: alert)
        }
    }

    func toggleVolumeAudioRoute() {
        guard let alert = currentAlert else { return }
        switch alert {
        case .volumeChange, .muted:
            performToggleVolumeAudioRoute(alert: alert)
        default:
            break
        }
    }

    private func performToggleVolumeAudioRoute(alert: NotchState.ContentType) {
        let screen = activeScreen

        withAnimation(selectedExpandAnimation) {
            VolumeHUDViewModel.shared.isAudioRouteExpanded.toggle()
            isExpanded = true
            hasActiveContent = true
            isNotchVisible = true
            displayedContent = alert
            state = .expanded(alert)
            let targetSize = effectiveTargetSize(for: alert, screen: screen)
            expandedContentSize = targetSize
            pillSize            = targetSize
        }

        windowController?.expand(
            to: pillSize,
            preserveHoverRetention: true
        )

        if VolumeHUDViewModel.shared.isAudioRouteExpanded {
            // Suspend dismiss timer while route picker drawer is open!
            dismissTimer?.cancel()
            dismissTimer = nil
        } else {
            // Resume dismiss timer when collapsed
            scheduleAlertDismiss(duration: 2.2, for: alert)
        }
    }

    // MARK: - Control Interaction & Internal Slider Suppression

    var isWithinControlCenterSliderSuppression: Bool {
        guard displayedContent == .emptySquareMenu, isExpanded else { return false }
        return isAdjustingControlCenterSlider || Date() < controlCenterSliderCooldownUntil
    }

    func markControlCenterSliderInteraction(module: ControlModuleKind) {
        isAdjustingControlCenterSlider = true
        controlCenterSliderCooldownUntil = Date().addingTimeInterval(0.7)
        beginControlInteraction()
    }

    func endControlCenterSliderInteraction(delay: TimeInterval = 0.35) {
        controlCenterSliderCooldownUntil = Date().addingTimeInterval(delay)
        isAdjustingControlCenterSlider = false
        endControlInteraction(delay: delay)
    }

    var isWithinNowPlayingVolumeSuppression: Bool {
        guard isExpanded, case .nowPlaying = displayedContent else { return false }
        return NowPlayingViewModel.shared.isVolumeExpanded || isAdjustingNowPlayingVolume || Date() < nowPlayingVolumeCooldownUntil
    }

    func markNowPlayingVolumeInteraction() {
        isAdjustingNowPlayingVolume = true
        nowPlayingVolumeCooldownUntil = Date().addingTimeInterval(0.7)
        beginControlInteraction()
    }

    func endNowPlayingVolumeInteraction(delay: TimeInterval = 0.35) {
        nowPlayingVolumeCooldownUntil = Date().addingTimeInterval(delay)
        isAdjustingNowPlayingVolume = false
        endControlInteraction(delay: delay)
    }

    func refreshSquareMenuBounds(animated: Bool = true) {
        guard isExpanded, displayedContent == .emptySquareMenu else { return }
        let screen = ScreenHelper.targetScreen
        let targetSize = effectiveTargetSize(for: .emptySquareMenu, screen: screen)
        guard expandedContentSize != targetSize || pillSize != targetSize else { return }
        windowController?.updateExpandedSize(to: targetSize)

        if animated {
            withAnimation(selectedExpandAnimation) {
                expandedContentSize = targetSize
                pillSize = targetSize
            }
        } else {
            expandedContentSize = targetSize
            pillSize = targetSize
        }
    }

    func setHoveringInteractiveScrollZone(_ isHovering: Bool) {
        if isHoveringInteractiveScrollZone != isHovering {
            isHoveringInteractiveScrollZone = isHovering
        }
    }

    func beginControlInteraction() {
        controlInteractionDebounceWorkItem?.cancel()
        controlInteractionDebounceWorkItem = nil
        isInteractingWithControl = true
    }

    func endControlInteraction(delay: TimeInterval = 0.25) {
        controlInteractionDebounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.isInteractingWithControl = false
        }
        controlInteractionDebounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Opens the Quick Action radial dial menu when hovering over the idle notch.
    func openSquareMenuFromIdle() {
        guard isNotchEnabled && !isScreenLocked && !isNotchTemporarilyHidden && !isMissionControlSuspended else { return }
        guard !isShowingOnboardingOrGreeting else { return }
        guard !isExpanded && activeLiveActivity == nil && currentAlert == nil else { return }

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
        alertTriggeredWhileExpanded = false
        isShowingSpacesSubpanel = false
        contentBeforeSquareMenu = nil

        let screen = ScreenHelper.targetScreen
        let targetSize = effectiveTargetSize(for: .emptySquareMenu, screen: screen)

        isHovered        = true
        isExpanded       = true
        hasActiveContent = true

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isNotchVisible           = true
            displayedCompactActivity = .emptySquareMenu
            displayedContent         = .emptySquareMenu
            expandedContentSize      = targetSize
            state                    = .expanded(.emptySquareMenu)
            isCompactWingsSwappingOut = false
        }

        windowController?.expand(
            to: targetSize,
            preserveHoverRetention: true,
            transitionGrace: 1.8
        )

        withAnimation(selectedExpandAnimation) {
            pillSize = targetSize
        }

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    // MARK: - Quick Action Square Menu Swipe Guard

    /// Determines whether switching to the Quick Action square menu via swipe/drag gestures is allowed.
    /// Region-targeted (Apple-grade precision):
    /// - If the cursor is currently inside a dedicated scrollable/drawable zone (Scribble canvas, Clipboard carousel cards,
    ///   Shelf file strip, Lyrics list, or active sliders), gesture switching is suppressed so that internal scrolling/drawing is 100% smooth.
    /// - If the cursor is on the header bar, top notch edge, margins, or any non-scrollable region of the card,
    ///   swiping to the Quick Action menu is fully allowed!
    var canSwipeToSquareMenu: Bool {
        guard isExpanded else { return false }
        guard displayedContent != .emptySquareMenu else { return false }
        guard !isInteractingWithControl && !isHoveringSlider else { return false }
        guard !isHoveringInteractiveScrollZone else { return false }

        if VolumeHUDViewModel.shared.isAudioRouteExpanded {
            return false
        }

        if isShowingOnboardingOrGreeting {
            return false
        }

        return true
    }

    func switchToSquareMenu(isUserGesture: Bool = false) {
        guard isNotchEnabled && !isScreenLocked && !isNotchTemporarilyHidden && !isMissionControlSuspended else { return }
        guard isExpanded else { return }
        guard displayedContent != .emptySquareMenu else { return }
        guard !isInteractingWithControl && !isHoveringSlider else { return }
        if isUserGesture && !canSwipeToSquareMenu { return }

        // Cancel any pending alert dismiss or hover-exit timer so the Quick Action Menu
        // never gets closed mid-interaction by an expiring alert timer!
        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil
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
        isShowingSpacesSubpanel = false

        // Remember currently active content so swiping right can restore it seamlessly
        if let current = displayedContent {
            contentBeforeSquareMenu = current
        } else if let live = activeLiveActivity {
            contentBeforeSquareMenu = live
        }

        let screen = ScreenHelper.targetScreen
        let targetSize = effectiveTargetSize(for: .emptySquareMenu, screen: screen)

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        withAnimation(selectedExpandAnimation) {
            state = .expanded(.emptySquareMenu)
            displayedContent = .emptySquareMenu
            expandedContentSize = targetSize
            pillSize = targetSize
        }

        windowController?.expand(
            to: targetSize,
            preserveHoverRetention: false,
            transitionGrace: 0.0
        )
    }

    func restoreFromSquareMenu(forceCloseSubpanel: Bool = false) {
        defer { schedulePromotionOfDeferredAlerts() }
        guard isExpanded, displayedContent == .emptySquareMenu else { return }
        guard !isInteractingWithControl && !isHoveringSlider else { return }
        if !forceCloseSubpanel && ControlCenterManager.shared.isBusyEditing { return }
        if forceCloseSubpanel {
            ControlCenterManager.shared.exitEditMode()
            windowController?.setKeyFocus(false)
        }

        // If the user is inside the Desktops Management subpanel and swipes right,
        // navigate back to the Quick Action radial dial instead of closing the menu.
        if isShowingSpacesSubpanel && !forceCloseSubpanel {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            withAnimation(selectedExpandAnimation) {
                isShowingSpacesSubpanel = false
            }
            return
        }

        guard let previous = contentBeforeSquareMenu ?? activeLiveActivity else {
            if activeLiveActivity != nil {
                showCompactWings()
            } else {
                hideCompletely()
            }
            return
        }

        contentBeforeSquareMenu = nil
        let screen = ScreenHelper.targetScreen
        let targetSize = effectiveTargetSize(for: previous, screen: screen)

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        withAnimation(selectedExpandAnimation) {
            state = .expanded(previous)
            displayedContent = previous
            expandedContentSize = targetSize
            pillSize = targetSize
            isShowingSpacesSubpanel = false
        }

        windowController?.expand(
            to: targetSize,
            preserveHoverRetention: true,
            transitionGrace: 1.8
        )
    }
}
