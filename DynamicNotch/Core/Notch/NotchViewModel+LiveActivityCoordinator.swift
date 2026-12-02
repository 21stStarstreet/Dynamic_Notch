// NotchViewModel+LiveActivityCoordinator.swift
// DynamicNotch / Core / Notch
//
// LiveActivity scheduling, priority/rotation slots, retention timers, and Satellite Orb coordination.

import SwiftUI
import Combine
import AppKit

extension NotchViewModel {

    // MARK: - Satellite Orb State (Concurrent HUDs & Live Activities)

    /// True when either the full multi-step onboarding or the 1-round welcome launch greeting is active.
    var isShowingOnboardingOrGreeting: Bool {
        activeOnboardingStep != nil || currentAlert == .welcomeGreeting || NotchOnboardingManager.shared.isGreetingOrOnboardingActive
    }

    /// Evaluates whether the main notch is currently occupied by a non-live element:
    /// (Alert, Welcome Greeting, Onboarding, Quick Action Menu, or Camera Mirror).
    /// In this state, persistent LiveActivities are displaced to satellite orbs.
    var isMainOccupiedByNonLiveContent: Bool {
        if let visible = currentVisibleContent {
            return !visible.isLiveActivity
        }
        if isShowingOnboardingOrGreeting { return true }
        if isPresentingAlert { return true }
        return false
    }

    /// Evaluates whether the Right Satellite slot is currently occupied
    /// by an active right alert or a background/secondary LiveActivity.
    var isRightSatelliteOccupied: Bool {
        if rightSatelliteAlert != nil {
            return true
        }
        return secondaryLiveActivity != nil
    }

    /// Left Satellite Content (Slot 3 - Left Flank):
    /// 1. Ephemeral collision alert assigned to the left satellite takes top priority.
    /// 2. When the main notch is occupied by non-live content (Greeting, Alert, Menu, Camera Mirror):
    ///    - If the Right Orb is occupied by an alert, primary LiveActivity steps into Left Orb.
    ///    - If 2 or more LiveActivities exist, the 2nd one steps into the Left Orb.
    /// 3. In normal operation (no non-live content):
    ///    - Tertiary LiveActivity steps into Left Orb ONLY if 3 or more concurrent LiveActivities exist!
    /// Mutual exclusivity: NEVER duplicates what is already in the main notch or right satellite!
    var leftSatelliteContent: NotchState.ContentType? {
        let mainKind = currentVisibleContent?.kindIdentifier
        let rightKind = secondaryLiveActivity?.kindIdentifier

        if let alert = leftSatelliteAlert {
            if alert.kindIdentifier == mainKind || alert.kindIdentifier == rightKind {
                return nil
            }
            return alert
        }

        let candidates = sortedLiveActivities
        guard !candidates.isEmpty else { return nil }

        if isMainOccupiedByNonLiveContent {
            if rightSatelliteAlert != nil {
                let primary = isLiveActivitySwapped && candidates.count >= 2 ? candidates[1] : candidates[0]
                if primary.kindIdentifier == mainKind || primary.kindIdentifier == rightKind {
                    return nil
                }
                return primary
            }
            guard candidates.count >= 2 else { return nil }
            let second = isLiveActivitySwapped ? candidates[0] : candidates[1]
            if second.kindIdentifier == mainKind || second.kindIdentifier == rightKind {
                return nil
            }
            return second
        }

        guard candidates.count >= 3 else { return nil }
        let tertiary = candidates[2]
        if tertiary.kindIdentifier == mainKind || tertiary.kindIdentifier == rightKind {
            return nil
        }
        return tertiary
    }

    /// True when the Left Satellite Orb should be visible flanking the left side of the notch
    var hasLeftSatelliteOrb: Bool {
        leftSatelliteContent != nil && hasActiveContent && !isScreenLocked && !isNotchTemporarilyHidden && !isMissionControlSuspended
    }

    func showLeftSatellite(content: NotchState.ContentType, duration: TimeInterval = 2.2) {
        guard !isScreenLocked, !isNotchTemporarilyHidden, !isMissionControlSuspended else { return }
        leftSatelliteDismissTimer?.cancel()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            leftSatelliteAlert = content
        }
        leftSatelliteDismissTimer = Just(())
            .delay(for: .seconds(duration), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.dismissLeftSatellite()
            }
    }

    func dismissLeftSatellite() {
        leftSatelliteDismissTimer?.cancel()
        leftSatelliteDismissTimer = nil
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            leftSatelliteAlert = nil
        }
    }

    func showRightSatellite(content: NotchState.ContentType, duration: TimeInterval = 2.2) {
        guard !isScreenLocked, !isNotchTemporarilyHidden, !isMissionControlSuspended else { return }
        rightSatelliteDismissTimer?.cancel()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            rightSatelliteAlert = content
        }
        rightSatelliteDismissTimer = Just(())
            .delay(for: .seconds(duration), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.dismissRightSatellite()
            }
    }

    func dismissRightSatellite() {
        rightSatelliteDismissTimer?.cancel()
        rightSatelliteDismissTimer = nil
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            rightSatelliteAlert = nil
        }
        consolidateSatelliteOrbs()
    }

    /// Automatically consolidates satellite orbs so that a single secondary task is NEVER
    /// stranded on the left side while the right slot is empty.
    func consolidateSatelliteOrbs() {
        guard let leftAlert = leftSatelliteAlert, rightSatelliteAlert == nil else { return }
        if !isRightSatelliteOccupied {
            leftSatelliteDismissTimer?.cancel()
            leftSatelliteDismissTimer = nil
            leftSatelliteAlert = nil
            let duration = leftAlert.defaultDuration ?? 2.2
            showRightSatellite(content: leftAlert, duration: duration)
        }
    }

    /// Routes an incoming satellite alert to the Right Satellite first (Slot 2);
    /// only falls back to the Left Satellite (Slot 3) when the right slot is occupied.
    func routeSatelliteAlert(content: NotchState.ContentType, duration: TimeInterval = 2.2) {
        if let rightAlert = rightSatelliteAlert, rightAlert.kindIdentifier == content.kindIdentifier {
            showRightSatellite(content: content, duration: duration)
            return
        }
        if let leftAlert = leftSatelliteAlert, leftAlert.kindIdentifier == content.kindIdentifier {
            showLeftSatellite(content: content, duration: duration)
            return
        }
        if isRightSatelliteOccupied {
            showLeftSatellite(content: content, duration: duration)
        } else {
            showRightSatellite(content: content, duration: duration)
        }
    }

    func promoteLeftSatelliteToMainNotch() {
        if isShowingOnboardingOrGreeting {
            if leftSatelliteAlert != nil {
                dismissLeftSatellite()
            } else {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                    isLiveActivitySwapped.toggle()
                }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            }
            return
        }

        if let alert = leftSatelliteAlert {
            dismissLeftSatellite()
            presentAlert(alert)
            return
        }

        if isPresentingAlert {
            dismissCurrentAlert()
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                let candidates = sortedLiveActivities
                if candidates.count >= 2 {
                    liveActivityCycleIndex = (liveActivityCycleIndex + 1) % candidates.count
                    isLiveActivitySwapped = (liveActivityCycleIndex % 2 != 0)
                }
                if let newPrimary = activeLiveActivity {
                    displayedCompactActivity = newPrimary
                }
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            return
        }

        let candidates = sortedLiveActivities
        guard candidates.count >= 3 else { return }

        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            liveActivityCycleIndex = (liveActivityCycleIndex + 2) % candidates.count
            isLiveActivitySwapped = (liveActivityCycleIndex % 2 != 0)
            if let newPrimary = activeLiveActivity {
                if isExpanded {
                    updateExpandedInPlace(to: newPrimary)
                } else {
                    displayedCompactActivity = newPrimary
                }
            }
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    var sortedLiveActivities: [NotchState.ContentType] {
        [activeScreenRecordingActivity, activeShortcutActivity, activeTimerActivity, activeNowPlaying, activeCalendarActivity, activeHotspotActivity, activeExternalDriveActivity, activeDownload]
            .compactMap { $0 }
            .sorted(by: { $0.priority > $1.priority })
    }

    private func liveActivity(atSlot slot: Int) -> NotchState.ContentType? {
        let candidates = sortedLiveActivities
        guard !candidates.isEmpty else { return nil }
        let count = candidates.count
        guard slot < count else { return nil }
        let index = (liveActivityCycleIndex + slot) % count
        return candidates[index]
    }

    var activeLiveActivity: NotchState.ContentType? {
        liveActivity(atSlot: 0)
    }

    /// True when an ephemeral alert/HUD (e.g. Volume, Brightness, Battery, Bluetooth, etc.) is actively presenting
    var isPresentingAlert: Bool {
        guard let alert = currentAlert, alert.isAlert else { return false }
        if let visible = currentVisibleContent, visible.isLiveActivity {
            return false
        }
        return true
    }

    /// Right Satellite Orb Content (Slot 2 - Right Flank):
    /// 1. Ephemeral alert actively displayed in the Right Satellite Orb.
    /// 2. When the main notch is occupied by non-live content (Greeting, Alert, Menu, Camera Mirror):
    ///    The dominant persistent LiveActivity rests in the Right Satellite Orb.
    /// 3. In normal operation (no non-live content):
    ///    A secondary LiveActivity rests in the Right Satellite Orb ONLY if at least 2 distinct concurrent LiveActivities exist!
    /// Mutual exclusivity: NEVER duplicates what is already displayed in the main notch!
    var secondaryLiveActivity: NotchState.ContentType? {
        let mainKind = currentVisibleContent?.kindIdentifier

        if let alert = rightSatelliteAlert {
            if alert.kindIdentifier == mainKind {
                return nil
            }
            return alert
        }

        let candidates = sortedLiveActivities
        guard !candidates.isEmpty else { return nil }

        // If the main notch is occupied by non-live content (Greeting, Alert, Menu, Camera Mirror):
        // The dominant LiveActivity steps into the Right Satellite Orb!
        if isMainOccupiedByNonLiveContent {
            let primary = isLiveActivitySwapped && candidates.count >= 2 ? candidates[1] : candidates[0]
            if primary.kindIdentifier == mainKind {
                return nil
            }
            if let alert = rightSatelliteAlert, alert.kindIdentifier == primary.kindIdentifier {
                return nil
            }
            return primary
        }

        // When the main notch is in normal operation displaying a LiveActivity:
        // A secondary LiveActivity can ONLY exist if there are at least 2 distinct concurrent LiveActivities!
        guard candidates.count >= 2 else { return nil }

        let secondary = isLiveActivitySwapped ? candidates[0] : candidates[1]
        let currentMain = mainKind ?? activeLiveActivity?.kindIdentifier
        if secondary.kindIdentifier == currentMain {
            return candidates.first(where: { $0.kindIdentifier != currentMain })
        }
        return secondary
    }

    /// True when the Satellite Orb should be visible beside the main notch
    var hasSecondaryLiveActivity: Bool {
        secondaryLiveActivity != nil && hasActiveContent && !isScreenLocked && !isNotchTemporarilyHidden && !isMissionControlSuspended
    }

    /// Swaps primary and secondary concurrent LiveActivities with a fluid Apple spring animation
    func swapLiveActivities() {
        guard hasSecondaryLiveActivity else { return }

        if isShowingOnboardingOrGreeting {
            if rightSatelliteAlert != nil {
                dismissRightSatellite()
            } else {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                    isLiveActivitySwapped.toggle()
                }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            }
            return
        }

        if let rightAlert = rightSatelliteAlert {
            dismissRightSatellite()
            presentAlert(rightAlert)
            return
        }

        if isPresentingAlert {
            // User interacted with the resting LiveActivity in the orb -> instantly dismiss the momentary alert and restore the LiveActivity to the main notch!
            dismissCurrentAlert()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            return
        }

        let candidates = sortedLiveActivities
        guard candidates.count >= 2 else { return }

        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            liveActivityCycleIndex = (liveActivityCycleIndex + 1) % candidates.count
            isLiveActivitySwapped = (liveActivityCycleIndex % 2 != 0)
            if let newPrimary = activeLiveActivity {
                if isExpanded {
                    updateExpandedInPlace(to: newPrimary)
                } else {
                    displayedCompactActivity = newPrimary
                }
            }
        }

        // Tactile Apple haptic pulse
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func assignLiveActivity(
        _ storage: inout NotchState.ContentType?,
        to liveActivity: NotchState.ContentType
    ) {
        guard storage != liveActivity else { return }
        if storage == nil {
            withAnimation(.spring(response: 0.44, dampingFraction: 0.70)) {
                storage = liveActivity
            }
        } else {
            storage = liveActivity
        }
    }

    // MARK: - LiveActivity Scheduling

    func processLiveActivity(_ liveActivity: NotchState.ContentType) {
        switch liveActivity {
        case .nowPlaying:
            assignLiveActivity(&activeNowPlaying, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .nowPlaying)
        case .download:
            assignLiveActivity(&activeDownload, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .download)
        case .timer:
            assignLiveActivity(&activeTimerActivity, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .timer)
        case .externalDrive:
            assignLiveActivity(&activeExternalDriveActivity, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .externalDrive)
        case .calendarEvent:
            assignLiveActivity(&activeCalendarActivity, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .calendarEvent)
        case .hotspot:
            assignLiveActivity(&activeHotspotActivity, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .hotspot)
        case .screenRecording:
            assignLiveActivity(&activeScreenRecordingActivity, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .screenRecording)
        case .shortcutRunning:
            assignLiveActivity(&activeShortcutActivity, to: liveActivity)
            updateLiveActivityRetentionTimer(for: liveActivity, kind: .shortcut)
        default:
            break
        }

        guard currentAlert == nil, !isShowingOnboardingOrGreeting, !isNotchTemporarilyHidden, !isMissionControlSuspended, let active = activeLiveActivity else { return }
        guard !isScreenLocked else { return }

        // Never interrupt the Quick Action Menu, Desktop Spaces Switcher, or Camera Mirror while expanded
        if isExpanded && (displayedContent == .emptySquareMenu || displayedContent == .cameraMirror) {
            if contentBeforeSquareMenu == nil || contentBeforeSquareMenu?.isLiveActivity == true {
                contentBeforeSquareMenu = active
            }
            return
        }

        let effectiveCurrent = pendingTransitionTarget ?? currentVisibleContent
        let shouldExpand     = (isHovered || (pendingTransitionTarget != nil && pendingTransitionExpand)) && !isScreenLocked

        if hasActiveContent {
            if let existing = effectiveCurrent,
               existing.updatesInPlace(with: active, isExpanded: shouldExpand) {
                if pendingTransitionTarget != nil {
                    pendingTransitionTarget = active
                } else if isExpanded && !isScreenLocked {
                    updateExpandedInPlace(to: active)
                } else {
                    updateCompactInPlace(to: active)
                }
            } else {
                transitionThroughCutout(to: active, expand: isHovered && !isScreenLocked)
            }
        } else {
            if isHovered && !isScreenLocked {
                expandFromIdleOrCompact(for: active)
            } else {
                emergeCompactFromIdle(for: active)
            }
        }
    }

    /// Centrally enforces the 5-minute retention policy for any LiveActivity that enters
    /// a paused or idle state, while keeping actively running activities alive indefinitely.
    func updateLiveActivityRetentionTimer(
        for activity: NotchState.ContentType,
        kind: LiveActivityKind
    ) {
        liveActivityRetentionTimers[kind]?.cancel()
        liveActivityRetentionTimers[kind] = nil

        if activity.isLiveActivityPausedOrIdle {
            let work = DispatchWorkItem { [weak self] in
                self?.endLiveActivity(ofKind: kind)
            }
            liveActivityRetentionTimers[kind] = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + NotchState.ContentType.liveActivityIdleRetentionDuration,
                execute: work
            )
        }
    }

    func endLiveActivity(ofKind kind: LiveActivityKind) {
        liveActivityRetentionTimers[kind]?.cancel()
        liveActivityRetentionTimers[kind] = nil

        let wasActive: Bool
        switch kind {
        case .nowPlaying:      wasActive = (activeNowPlaying != nil)
        case .download:        wasActive = (activeDownload != nil)
        case .timer:           wasActive = (activeTimerActivity != nil)
        case .externalDrive:   wasActive = (activeExternalDriveActivity != nil)
        case .calendarEvent:   wasActive = (activeCalendarActivity != nil)
        case .hotspot:         wasActive = (activeHotspotActivity != nil)
        case .screenRecording: wasActive = (activeScreenRecordingActivity != nil)
        case .shortcut:        wasActive = (activeShortcutActivity != nil)
        }
        guard wasActive else { return }

        withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
            switch kind {
            case .nowPlaying:
                activeNowPlaying = nil
            case .download:
                activeDownload = nil
            case .timer:
                activeTimerActivity = nil
            case .externalDrive:
                activeExternalDriveActivity = nil
            case .calendarEvent:
                activeCalendarActivity = nil
            case .hotspot:
                activeHotspotActivity = nil
            case .screenRecording:
                activeScreenRecordingActivity = nil
            case .shortcut:
                activeShortcutActivity = nil
            }

            let remainingCount = sortedLiveActivities.count
            if remainingCount < 2 {
                isLiveActivitySwapped = false
                liveActivityCycleIndex = 0
            } else if liveActivityCycleIndex >= remainingCount {
                liveActivityCycleIndex = 0
            }
        }

        guard currentAlert == nil, !isShowingOnboardingOrGreeting, !isMissionControlSuspended else { return }
        guard !isScreenLocked else { return }

        // Never interrupt the Quick Action Menu, Desktop Spaces Switcher, or Camera Mirror while expanded
        if isExpanded && (displayedContent == .emptySquareMenu || displayedContent == .cameraMirror) {
            if contentBeforeSquareMenu?.isLiveActivity == true {
                contentBeforeSquareMenu = activeLiveActivity
            }
            return
        }

        if let fallbackLive = activeLiveActivity {
            let effectiveCurrent   = pendingTransitionTarget ?? currentVisibleContent
            let mouseOverNotch     = windowController?.isMouseOverPhysicalNotch() ?? false
            if mouseOverNotch {
                isHovered = true
            }
            let shouldExpand       = (isHovered || isExpanded || mouseOverNotch || (pendingTransitionTarget != nil && pendingTransitionExpand)) && !isScreenLocked

            if hasActiveContent {
                if let existing = effectiveCurrent,
                   existing.updatesInPlace(with: fallbackLive, isExpanded: shouldExpand) {
                    if pendingTransitionTarget != nil {
                        pendingTransitionTarget = fallbackLive
                    } else if isExpanded && !isScreenLocked {
                        updateExpandedInPlace(to: fallbackLive)
                    } else if shouldExpand {
                        expandFromIdleOrCompact(for: fallbackLive)
                    } else {
                        updateCompactInPlace(to: fallbackLive)
                    }
                } else {
                    transitionThroughCutout(to: fallbackLive, expand: shouldExpand)
                }
            } else {
                if shouldExpand {
                    expandFromIdleOrCompact(for: fallbackLive)
                } else {
                    emergeCompactFromIdle(for: fallbackLive)
                }
            }
        } else {
            // No LiveActivity and no Alert remaining -> smoothly collapse and hide!
            hideCompletely()
        }
    }
}
