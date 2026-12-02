// NotchViewModel+Presentation.swift
// DynamicNotch / Core / Notch
//
// Routing entry point, alert queue presentation, lock screen state transitions,
// and engagement-aware alert deferral.

import SwiftUI
import Combine

extension NotchViewModel {

    // MARK: - Routing Entry Point

    func handleIncoming(_ content: NotchState.ContentType) {
        guard isNotchEnabled else { return }

        if content.isLiveActivity {
            processLiveActivity(content)
        } else {
            handleAlertIncoming(content)
        }
    }

    private func isHUDIndicator(_ content: NotchState.ContentType) -> Bool {
        switch content {
        case .volumeChange, .brightnessChange, .keyboardBrightnessChange, .muted:
            return true
        default:
            return false
        }
    }

    func handleAlertIncoming(_ alert: NotchState.ContentType) {
        if isMissionControlSuspended {
            priorityQueue.enqueueDeferred(alert)
            return
        }

        // Case 0: ONBOARDING OR WELCOME GREETING ACTIVE
        // When the Onboarding flow or Welcome Greeting is occupying the main notch:
        // Do not interrupt the presentation. Route the incoming alert
        // to the Satellite Orbs: to the right by default, or to the left if the right is full!
        if isShowingOnboardingOrGreeting {
            let duration = alert.defaultDuration ?? 2.2
            routeSatelliteAlert(content: alert, duration: duration)
            return
        }

        // Case 0b: USER IS ENGAGED WITH AN ACTION
        // While the user works inside or views an active action (Music, Timer, Notes,
        // Clipboard, Shelf, Quick Actions Menu, Camera Mirror, Calendar, etc.),
        // system-initiated transient alerts must NOT replace it or displace it into an orb!
        // They wait on the side (Satellite Orb) and, once the user is done, glide into the main island.
        if shouldDeferAlertWhileEngaged(alert) {
            deferAlertWhileEngaged(alert)
            return
        }

        // Case 1: If an ephemeral alert is already displayed in either Satellite Orb,
        // and this incoming alert is of the SAME kind (e.g. repeated keyboard brightness keystrokes) ->
        // update the respective Satellite Orb in-place and refresh its dismiss timer!
        if let rightAlert = rightSatelliteAlert, rightAlert.kindIdentifier == alert.kindIdentifier {
            showRightSatellite(content: alert, duration: alert.defaultDuration ?? 2.2)
            return
        }
        if let leftAlert = leftSatelliteAlert, leftAlert.kindIdentifier == alert.kindIdentifier {
            showLeftSatellite(content: alert, duration: alert.defaultDuration ?? 2.2)
            return
        }

        // Case 2: If the main notch is currently presenting an alert of the SAME kind
        // (e.g. continuous volume adjustments or continuous keyboard brightness adjustments):
        // It belongs in the main notch! Hand it over to enqueueAlert to update in-place smoothly.
        if let current = currentAlert, current.kindIdentifier == alert.kindIdentifier {
            enqueueAlert(alert)
            return
        }

        // Case 3: If the main notch is currently presenting a DIFFERENT active alert:
        // (e.g. Display Brightness is in main notch, and Keyboard Brightness arrives;
        //  or Volume is in main notch, and Screen/Keyboard Brightness arrives):
        if let current = currentAlert {
            if isHUDIndicator(alert) {
                let duration = alert.defaultDuration ?? 2.2

                // If the incoming alert is Keyboard Brightness -> route to Satellite Orb (right first, left if occupied)!
                if case .keyboardBrightnessChange = alert {
                    routeSatelliteAlert(content: alert, duration: duration)
                    return
                }

                // If the incoming alert is Display Brightness:
                if case .brightnessChange = alert {
                    if case .keyboardBrightnessChange(let kbVal) = current {
                        // Hand keyboard off to satellite orb and let display brightness take main notch
                        routeSatelliteAlert(content: .keyboardBrightnessChange(kbVal), duration: duration)
                        currentAlert = nil
                        enqueueAlert(alert)
                        return
                    } else {
                        // Main notch is occupied by another alert (e.g. Volume) -> route Display Brightness to satellite orb!
                        routeSatelliteAlert(content: alert, duration: duration)
                        return
                    }
                }

                // If the incoming alert is Volume:
                if case .volumeChange = alert, isHUDIndicator(current) {
                    // Hand the existing HUD to satellite and let Volume take the main notch
                    routeSatelliteAlert(content: current, duration: duration)
                    currentAlert = nil
                    enqueueAlert(alert)
                    return
                }
            }
        }

        enqueueAlert(alert)
    }

    // MARK: - Alert Presentation & Queue

    func enqueueAlert(_ alert: NotchState.ContentType) {
        guard !isNotchTemporarilyHidden, !isMissionControlSuspended else { return }
        presentAlert(alert)
    }

    func presentAlert(_ alert: NotchState.ContentType) {
        let effectiveCurrent   = pendingTransitionTarget ?? currentVisibleContent
        let wasAlreadyExpanded = isExpanded || isHovered || VolumeHUDViewModel.shared.isAudioRouteExpanded || (pendingTransitionTarget != nil && pendingTransitionExpand)
        let isHUDIndicator: Bool = {
            switch alert {
            case .volumeChange, .brightnessChange, .keyboardBrightnessChange, .muted:
                return true
            default:
                return false
            }
        }()
        let shouldExpand       = (!alert.prefersCompactPresentation || wasAlreadyExpanded || VolumeHUDViewModel.shared.isAudioRouteExpanded || (activeLiveActivity != nil && !isHUDIndicator)) && !isScreenLocked
        let duration           = alert.idleInactivityDuration ?? alert.defaultDuration ?? 3.0

        if let current = currentAlert, current != alert {
            // Check if this incoming alert is an in-place update of the active indicator
            // (e.g. continuous volume adjustments of the same indicator)
            let isSameIndicatorUpdate = (effectiveCurrent?.updatesInPlace(with: alert, isExpanded: shouldExpand) == true)
                || current.updatesInPlace(with: alert, isExpanded: shouldExpand)

            let isAudioStateTransition: Bool = {
                switch (current, alert) {
                case (.muted, .volumeChange), (.volumeChange, .muted):
                    return true
                default:
                    return false
                }
            }()

            if !isSameIndicatorUpdate && !isAudioStateTransition {
                // Do not allow an unrelated lower priority alert to interrupt an active higher priority alert!
                if alert.priority < current.priority {
                    return
                }
            }
        }

        currentAlert = alert

        if hasActiveContent {
            if let existing = effectiveCurrent,
               existing.updatesInPlace(with: alert, isExpanded: shouldExpand) {
                // Continuous update of the SAME active indicator (e.g. volume / brightness steps)
                if pendingTransitionTarget != nil {
                    // Phase 1 is currently animating towards cutout; do NOT cancel compactSwapWorkItem!
                    // Updating pendingTransitionTarget ensures Phase 2 will display the freshest value.
                    pendingTransitionTarget = alert
                    pendingTransitionExpand = shouldExpand
                    scheduleAlertDismiss(duration: duration + 0.26, for: alert)
                } else if shouldExpand {
                    compactSwapWorkItem?.cancel()
                    compactSwapWorkItem = nil
                    if isExpanded {
                        updateExpandedInPlace(to: alert)
                    } else {
                        expandFromIdleOrCompact(for: alert)
                    }
                    if !isHovered || alertTriggeredWhileExpanded {
                        if !VolumeHUDViewModel.shared.isAudioRouteExpanded {
                            scheduleAlertDismiss(duration: duration, for: alert)
                        }
                    }
                } else {
                    compactSwapWorkItem?.cancel()
                    compactSwapWorkItem = nil
                    updateCompactInPlace(to: alert)
                    scheduleAlertDismiss(duration: duration, for: alert)
                }
            } else {
                // Distinct action! Smoothly shrink the current menu/wings into the physical notch,
                // disappear, and then grow the new alert!
                compactSwapWorkItem?.cancel()
                compactSwapWorkItem = nil
                alertTriggeredWhileExpanded = wasAlreadyExpanded
                transitionThroughCutout(to: alert, expand: shouldExpand)
                scheduleAlertDismiss(duration: duration + 0.26, for: alert)
            }
        } else {
            compactSwapWorkItem?.cancel()
            compactSwapWorkItem = nil
            alertTriggeredWhileExpanded = false
            let mouseOverNotch = windowController?.isMouseOverPhysicalNotch() ?? false
            if mouseOverNotch {
                isHovered = true
            }
            let shouldExpandHUD = isHUDIndicator ? wasAlreadyExpanded : (shouldExpand || mouseOverNotch)
            if shouldExpandHUD {
                expandFromIdleOrCompact(for: alert)
            } else {
                emergeCompactFromIdle(for: alert)
            }
            scheduleAlertDismiss(duration: duration, for: alert)
        }
    }

    func scheduleAlertDismiss(duration: TimeInterval, for alert: NotchState.ContentType) {
        if case .onboarding = alert { return }
        if case .welcomeGreeting = alert { return }
        if case .cameraMirror = alert { return }
        if isShowingOnboardingOrGreeting { return }
        if (displayedContent == .cameraMirror || currentAlert == .cameraMirror) && pendingTransitionTarget == nil { return }
        if isHovered { return }
        if isInteractingWithControl || isHoveringSlider { return }

        dismissTimer?.cancel()
        dismissTimer = Just(())
            .delay(for: .seconds(duration), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, !self.isShowingOnboardingOrGreeting else { return }
                self.onAlertCompleted()
            }
    }

    func onAlertCompleted(force: Bool = false) {
        defer { schedulePromotionOfDeferredAlerts() }
        if isShowingOnboardingOrGreeting {
            return
        }
        if !force && (isHovered || isInteractingWithControl || isHoveringSlider || shouldSuppressAutoCollapse) {
            return
        }
        if !force && currentAlert == .shelf && !ShelfManager.shared.items.isEmpty {
            // Retain shelf while items are held in the shelf tray
            return
        }
        if force {
            hoverExitTimer?.cancel()
            hoverExitTimer = nil
            isHovered = false
        }
        VolumeHUDViewModel.shared.reset()
        dismissTimer?.cancel()
        dismissTimer = nil

        if isExpanded && (displayedContent?.isInteractiveActionCard == true || currentAlert?.isInteractiveActionCard == true) {
            collapseToIdleOrCompact()
            return
        }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
            currentAlert = nil
        }

        let wasExpandedByHover = alertTriggeredWhileExpanded
        alertTriggeredWhileExpanded = false

        if let next = priorityQueue.popNextAlert() {
            presentAlert(next)
        } else if isScreenLocked {
            returnToLockScreenState()
        } else if let live = activeLiveActivity {
            // Check if cursor is directly on the physical notch at this moment
            let isOverPhysicalNotch = windowController?.isMouseOverPhysicalNotch() ?? false

            // The background LiveActivity should ONLY be expanded if it was ALREADY expanded before the alert,
            // AND the user's cursor is physically resting over the notch right now!
            // If explicitly dismissed (`force == true`), return to compact wings instead of immediately re-expanding.
            let shouldExpandLive = !force && !isScreenLocked && wasExpandedByHover && isOverPhysicalNotch
            isHovered = shouldExpandLive

            // Smoothly shrink the finished alert into the physical notch,
            // disappear, and then grow the active LiveActivity (Compact wings by default)!
            transitionThroughCutout(to: live, expand: shouldExpandLive)
            consolidateSatelliteOrbs()
        } else if let pendingSatelliteAlert = rightSatelliteAlert ?? leftSatelliteAlert {
            if rightSatelliteAlert != nil {
                dismissRightSatellite()
            } else {
                dismissLeftSatellite()
            }
            presentAlert(pendingSatelliteAlert)
        } else {
            // Nothing left at all -> smoothly collapse into the physical notch!
            isHovered = false
            hideCompletely()
        }
    }

    private func returnToLockScreenState() {
        if displayedContent == .cameraMirror {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil

        let screen = activeScreen
        let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size
        let compactSize = NotchPositionCalculator.compactFrame(for: screen).size

        // Phase 1 (0.24s): Smoothly shrink the momentary alert wings into the physical notch
        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
            isExpanded = false
            isCompactWingsSwappingOut = true
            pillSize = hiddenSize
        }

        // Phase 2 (+0.24s): Once inside the notch, clear the alert's compact activity
        // and emerge the lock screen wings (lock icon + "Kilitli")
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isScreenLocked, self.currentAlert == nil else { return }

            self.displayedCompactActivity = nil
            self.windowController?.collapseToCompact()
            self.unmountHiddenLayersImmediately()

            withAnimation(SpringConfig.compactAppear) {
                self.hasActiveContent = true
                self.isNotchVisible = true
                self.isExpanded = false
                self.isCompactWingsSwappingOut = false
                self.pillSize = compactSize
            }
        }
        compactSwapWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
    }

    // MARK: - Lock Screen Handling

    func handleScreenLockChanged(_ locked: Bool) {
        if locked {
            wasShowingCameraMirrorBeforeMissionControl = false
            isScreenLocked = true
            isLockScreenUnlocking = false
            hoverExitTimer?.cancel()
            hoverExitTimer = nil
            isHovered = false
            currentAlert = nil
            priorityQueue.clearAll()
            displayedCompactActivity = nil

            windowController?.onScreenLocked()
            syncObserverPauseStates()

            let screen = activeScreen
            let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size
            let compactSize = NotchPositionCalculator.compactFrame(for: screen).size

            let wasActiveAndVisible = hasActiveContent && isNotchVisible && pillSize.width > hiddenSize.width + 10

            if wasActiveAndVisible {
                // Phase 1 (0.24s): Smoothly retract the outgoing action into the physical camera cutout!
                // Outgoing content remains rendered in the wings while sliding inside and shrinking.
                withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                    self.isExpanded = false
                    self.isCompactWingsSwappingOut = true
                    self.pillSize = hiddenSize
                }

                // Phase 2 (+0.24s, inside cutout): Atomically switch to lock screen and emerge lock wings!
                let work = DispatchWorkItem { [weak self] in
                    guard let self, self.isScreenLocked else { return }
                    self.displayedCompactActivity = nil
                    self.windowController?.collapseToCompact()
                    self.unmountHiddenLayersImmediately()

                    withAnimation(SpringConfig.compactAppear) {
                        self.hasActiveContent = true
                        self.isNotchVisible = true
                        self.isExpanded = false
                        self.isCompactWingsSwappingOut = false
                        self.pillSize = compactSize
                    }
                }
                compactSwapWorkItem = work
                isScreenLocked = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
            } else {
                // Notch was idle/hidden -> directly emerge the lock wings from the camera cutout!
                isScreenLocked = true
                displayedCompactActivity = nil
                windowController?.collapseToCompact()
                unmountHiddenLayersImmediately()

                withAnimation(SpringConfig.compactAppear) {
                    self.hasActiveContent = true
                    self.isNotchVisible = true
                    self.isExpanded = false
                    self.isCompactWingsSwappingOut = false
                    self.pillSize = compactSize
                }
            }
        } else {
            guard isScreenLocked else { return }

            // 1. Unlocked animation (green lock.open.fill + "Açıldı")
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                isLockScreenUnlocking = true
            }

            // 2. Vanish into notch effect (Yok olma efekti)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
                guard let self, self.isScreenLocked else { return }

                let screen = activeScreen
                let hiddenSize = NotchPositionCalculator.hiddenFrame(for: screen).size

                withAnimation(SpringConfig.collapse) {
                    self.isLockScreenUnlocking = false
                    self.isScreenLocked = false
                    self.hasActiveContent = false
                    self.isCompactWingsSwappingOut = true
                    self.displayedCompactActivity = nil
                    self.pillSize = hiddenSize
                }
                self.windowController?.hideToIdle()
                self.syncObserverPauseStates()

                // 3. Emerge active item with animation effect, if present
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
                    guard let self else { return }
                    self.isCompactWingsSwappingOut = false
                    self.windowController?.onScreenUnlocked()

                    if self.activeLiveActivity != nil {
                        self.showCompactWings()
                    } else if self.currentAlert != nil {
                        // Let alert resume or finish
                    } else {
                        self.hideCompletely()
                    }
                }
            }
        }
    }

    // MARK: - Engagement-Aware Alert Deferral

    /// `true` while the user is actively working inside or viewing any action card
    /// (e.g. Now Playing music, Timer, Quick Actions, Clipboard, Shelf, Notes, Reminders,
    /// Calendar, External Drive, Camera Mirror, etc.), or interacting with notch controls.
    var isEngagedWithAction: Bool {
        guard !isScreenLocked, !isShowingOnboardingOrGreeting, !isMissionControlSuspended else { return false }

        // Any expanded card on screen means the user is actively viewing or interacting with an action!
        if isExpanded { return true }

        // Active hover or control/slider interaction in compact mode
        if isHovered || isInteractingWithControl || isHoveringSlider { return true }
        if windowController?.isPanelKeyWindow == true { return true }

        return false
    }

    /// Only system-initiated transient alerts wait on the side.
    /// Results of the user's explicit action (saved note, ejected disk, focus toggle, screenshot...)
    /// and interactive action cards present immediately as before.
    private func shouldDeferAlertWhileEngaged(_ alert: NotchState.ContentType) -> Bool {
        guard isEngagedWithAction else { return false }

        // If the current card in the main notch is ALREADY the same kind of alert
        // (e.g. user is actively viewing/adjusting Volume HUD and presses volume again),
        // let it update in-place in the main notch!
        let activeMainKind = (currentAlert ?? displayedContent)?.kindIdentifier
        if activeMainKind == alert.kindIdentifier {
            return false
        }

        // Mute / VolumeChange transitions while Volume HUD is already active
        if (activeMainKind == "volumeChange" || activeMainKind == "muted") &&
           (alert.kindIdentifier == "volumeChange" || alert.kindIdentifier == "muted") {
            return false
        }

        // Never defer user-initiated action cards (notes, clipboard, shelf...)
        if alert.isInteractiveActionCard { return false }

        // While Camera Mirror is open, route all other automatic system alerts
        // (Focus changes, screenshots, drive ejections, etc.) to Satellite Orbs so Mirror never closes.
        if isExpanded && (displayedContent == .cameraMirror || currentAlert == .cameraMirror) {
            return true
        }

        // Transient system & HUD alerts that must wait on the side (Satellite Orb)
        // instead of kicking the user out of their active action:
        switch alert {
        case .batteryLow, .batteryCharging, .batteryFull,
             .bluetoothConnected, .bluetoothDisconnected,
             .wifiConnected, .wifiDisconnected, .vpnConnected,
             .noInternet, .calendarAlert, .hotspotLowBattery,
             .muted, .volumeChange, .brightnessChange, .keyboardBrightnessChange:
            return true
        default:
            return false
        }
    }

    private func deferAlertWhileEngaged(_ alert: NotchState.ContentType) {
        priorityQueue.enqueueDeferred(alert)
        // Visible "waiting on the side" indicator in Satellite Orb for its natural display duration.
        // It stays refreshed as long as repeated events arrive (e.g. continuous volume adjustments).
        let orbDuration = alert.defaultDuration ?? 2.5
        routeSatelliteAlert(content: alert, duration: orbDuration)
    }

    /// Re-checks shortly after any collapse/close whether deferred alerts can now come to the main island.
    func schedulePromotionOfDeferredAlerts() {
        guard priorityQueue.hasDeferredAlerts else { return }
        deferredPromotionWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.promoteDeferredAlertsIfPossible()
        }
        deferredPromotionWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func promoteDeferredAlertsIfPossible() {
        deferredPromotionWorkItem = nil
        priorityQueue.pruneExpiredDeferredAlerts()
        guard priorityQueue.hasDeferredAlerts else { return }
        guard !isScreenLocked, !isShowingOnboardingOrGreeting, !isNotchTemporarilyHidden, !isMissionControlSuspended else { return }

        // Still busy (card expanded/engaged, alert currently on screen, transition running): retry later.
        guard !isEngagedWithAction,
              currentAlert == nil,
              pendingTransitionTarget == nil else {
            schedulePromotionOfDeferredAlerts()
            return
        }

        let ready = priorityQueue.drainReadyDeferredAlerts()

        // Remove the waiting orbs for these alerts; they glide into the main island now.
        for alert in ready {
            if rightSatelliteAlert?.kindIdentifier == alert.kindIdentifier { dismissRightSatellite() }
            if leftSatelliteAlert?.kindIdentifier == alert.kindIdentifier { dismissLeftSatellite() }
        }

        guard let first = ready.first else { return }
        priorityQueue.appendAlerts(Array(ready.dropFirst()))
        presentAlert(first)
    }
}
