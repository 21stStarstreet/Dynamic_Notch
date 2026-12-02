// NotchViewModel+FeatureToggles.swift
// DynamicNotch / Core / Notch
//
// Hotkey & Dock toggles for Clipboard, Timer Setup, Shelf, Scribble, Quick Note,
// Quick Reminder, Screenshot OCR, Camera Mirror, Focus, External Drives, Calendar, Hotspot, and Shortcuts.

import SwiftUI
import AppKit

extension NotchViewModel {

    // MARK: - Clipboard History Toggle (Cmd + V HotKey)

    func toggleClipboardManager() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        // If clipboard card is already expanded on screen, smoothly toggle it closed!
        if isExpanded {
            if case .clipboard = displayedContent {
                dismissCurrentAlert()
                return
            }
            if let current = currentAlert, case .clipboard = current {
                dismissCurrentAlert()
                return
            }
        }

        let items = clipboardObserver.clipboardItems
        handleIncoming(.clipboard(items))
    }

    func updateClipboardItems(_ newItems: [ClipboardObserver.ClipboardItem]) {
        guard isNotchEnabled && !isScreenLocked else { return }
        guard !newItems.isEmpty else {
            dismissCurrentAlert()
            return
        }
        let updatedContent = NotchState.ContentType.clipboard(newItems)
        currentAlert = updatedContent
        updateExpandedInPlace(to: updatedContent)
    }

    // MARK: - Timer Setup Toggle (Option + Shift + T HotKey)

    func toggleTimerManager() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        // If a countdown timer is already active (running or paused):
        if let activeTimer = timerObserver.activeTimer {
            let timerContent = NotchState.ContentType.timer(activeTimer)

            // If the active timer's expanded card is ALREADY open, smoothly collapse it!
            if isExpanded {
                if case .timer = displayedContent {
                    showCompactWings()
                    return
                }
                // If Timer Setup or an alert is currently showing, dismiss it
                if currentAlert != nil {
                    dismissCurrentAlert()
                }
                // Switch directly to the active timer's expanded card
                dismissTimer?.cancel()
                dismissTimer = nil
                currentAlert = nil
                updateExpandedInPlace(to: timerContent)
                return
            }

            // In compact mode or idle, open the running timer's live activity card!
            expandFromIdleOrCompact(for: timerContent)
            return
        }

        // If no timer is active: toggle Timer Setup modal
        if isExpanded {
            if case .timerSetup = displayedContent {
                dismissCurrentAlert()
                return
            }
            if let current = currentAlert, case .timerSetup = current {
                dismissCurrentAlert()
                return
            }
        }

        handleIncoming(.timerSetup)
    }

    // MARK: - Temporary File Shelf Toggle (Faz 3 Drag & Drop Shelf)

    func toggleShelf() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        if isExpanded {
            if case .shelf = displayedContent {
                dismissShelf()
                return
            }
            if let current = currentAlert, case .shelf = current {
                dismissShelf()
                return
            }
        }

        handleIncoming(.shelf)
    }

    func dismissShelf() {
        guard currentAlert == .shelf else { return }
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
    }

    // MARK: - Scribble HUD Toggle (Option + Shift + W HotKey)

    func toggleScribble() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        if isExpanded {
            if case .scribble = displayedContent {
                dismissCurrentAlert()
                return
            }
            if let current = currentAlert, case .scribble = current {
                dismissCurrentAlert()
                return
            }
        }

        handleIncoming(.scribble)
    }

    // MARK: - Quick Note Toggle (Option + Shift + N HotKey)

    func toggleQuickNote() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        if isExpanded {
            if case .quickNote = displayedContent {
                dismissCurrentAlert()
                return
            }
            if let current = currentAlert, case .quickNote = current {
                dismissCurrentAlert()
                return
            }
        }

        handleIncoming(.quickNote)
    }

    func saveQuickNote(text: String) {
        NotesService.shared.createNote(text: text) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let title):
                // Smoothly transition from composer card to confirmation HUD
                self.dismissTimer?.cancel()
                self.dismissTimer = nil
                self.currentAlert = nil
                self.handleIncoming(.quickNoteSaved(title: title))
            case .failure(let error):
                #if DEBUG
                print("[DynamicNotch] Failed to save note to Apple Notes: \(error.localizedDescription)")
                #else
                _ = error
                #endif
                self.dismissCurrentAlert()
            }
        }
    }

    // MARK: - Quick Reminder Toggle (Option + Shift + R HotKey)

    func toggleQuickReminder() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        if isExpanded {
            if case .quickReminder = displayedContent {
                dismissCurrentAlert()
                return
            }
            if let current = currentAlert, case .quickReminder = current {
                dismissCurrentAlert()
                return
            }
        }

        handleIncoming(.quickReminder)
    }

    func saveQuickReminder(text: String, dueOption: ReminderDueOption, isHighPriority: Bool) {
        RemindersService.shared.createReminder(
            title: text,
            dueOption: dueOption,
            isHighPriority: isHighPriority
        ) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let title):
                // Smoothly transition from composer card to confirmation HUD
                self.dismissTimer?.cancel()
                self.dismissTimer = nil
                self.currentAlert = nil
                self.handleIncoming(.quickReminderSaved(title: title))
            case .failure(let error):
                #if DEBUG
                print("[DynamicNotch] Failed to save reminder to Apple Reminders: \(error.localizedDescription)")
                #else
                _ = error
                #endif
                self.dismissCurrentAlert()
            }
        }
    }

    // MARK: - Quick Screenshot & OCR (Quick Actions Dock)

    func triggerQuickScreenshotOCR() {
        guard isNotchEnabled && !isScreenLocked else { return }

        // 1. Temporarily dismiss notch so screen selection is 100% unobstructed
        hideCompletely()
        TempFileJanitor.pruneStaleFilesAsync()

        // 2. Run screencapture asynchronously on background queue
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("DynamicNotch_OCR_\(UUID().uuidString).png")

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            // -i: interactive select, -r: suppress audio, save to file
            process.arguments = ["-i", "-r", tempURL.path]

            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                return
            }

            guard FileManager.default.fileExists(atPath: tempURL.path),
                  let image = NSImage(contentsOf: tempURL) else {
                // User pressed Esc or cancelled
                try? FileManager.default.removeItem(at: tempURL)
                return
            }

            // Always write captured image to clipboard
            DispatchQueue.main.async {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([image])
            }

            Task {
                let recognizedText = await VisionOCRService.shared.recognizeText(from: image)
                let previewThumbnail = ClipboardObserver.makePreviewThumbnail(
                    url: tempURL,
                    fallbackImage: image,
                    maxPixelSize: 512
                ) ?? image

                await MainActor.run {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

                    if let text = recognizedText, !text.isEmpty {
                        // Put recognized text on pasteboard
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)

                        let item = ScreenshotItem(fileURL: tempURL, thumbnail: previewThumbnail, recognizedText: text)
                        self.handleIncoming(.screenshot(item))
                    } else {
                        let item = ScreenshotItem(fileURL: tempURL, thumbnail: previewThumbnail, recognizedText: nil)
                        self.handleIncoming(.screenshot(item))
                    }
                }
            }
        }
    }

    func toggleCameraMirror() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        if isExpanded {
            if case .cameraMirror = displayedContent {
                CameraCaptureManager.shared.stopSession()
                collapseToIdleOrCompact()
                return
            }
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
            contentBeforeSquareMenu = nil
            isShowingSpacesSubpanel = false
            ControlCenterManager.shared.exitEditMode()
            windowController?.setKeyFocus(false)
            VolumeHUDViewModel.shared.isAudioRouteExpanded = false
            NowPlayingViewModel.shared.isAudioRouteExpanded = false
            NowPlayingViewModel.shared.isVolumeExpanded = false
            currentAlert = nil
            hasActiveContent = true
            isExpanded = true
            isCompactWingsSwappingOut = false
            updateExpandedInPlace(to: .cameraMirror)
            return
        }

        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil
        alertTriggeredWhileExpanded = false
        currentAlert = nil
        expandFromIdleOrCompact(for: .cameraMirror)
    }

    func toggleFocusMode() {
        guard isNotchEnabled && !isScreenLocked else { return }
        ControlCenterManager.shared.toggleFocusInPlace(viewModel: self)
    }

    // MARK: - Spotify Permission Dialog Toggle

    func toggleSpotifyPermissionDialog() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        // If Spotify permission dialog is already displayed, smoothly collapse/dismiss it
        if isExpanded {
            if case .accessibilityPermissionRequired = displayedContent {
                dismissCurrentAlert()
                return
            }
            if let current = currentAlert, case .accessibilityPermissionRequired = current {
                dismissCurrentAlert()
                return
            }
        }

        handleIncoming(.accessibilityPermissionRequired)
    }

    // MARK: - External Drive Toggle (Option + Shift + E HotKey)

    func toggleExternalDriveManager() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        let drives = ExternalDriveManager.shared.mountedDrives
        guard !drives.isEmpty else {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            return
        }

        let driveContent = NotchState.ContentType.externalDrive(drives)

        if isExpanded {
            if case .externalDrive = displayedContent {
                showCompactWings()
                return
            }
            if currentAlert != nil {
                dismissCurrentAlert()
            }
            dismissTimer?.cancel()
            dismissTimer = nil
            currentAlert = nil
            updateExpandedInPlace(to: driveContent)
            return
        }

        expandFromIdleOrCompact(for: driveContent)
    }

    // MARK: - Calendar Toggle (Option + Shift + C HotKey)

    func toggleCalendarManager() {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }

        if isExpanded {
            if case .calendarEvent = displayedContent {
                showCompactWings()
                return
            }
            if case .calendarAlert = currentAlert {
                dismissCurrentAlert()
                return
            }
        }

        if let cached = CalendarManager.shared.activeOrNextEvent
            ?? CalendarManager.shared.todayEvents.first
            ?? CalendarManager.shared.todayReminders.first {
            presentCalendarCard(cached)
            CalendarManager.shared.fetchEvents(resetStore: true) { [weak self] in
                guard let self else { return }
                guard case .calendarEvent(let shown) = self.displayedContent, !shown.isPlaceholder else { return }
                let schedule = CalendarManager.shared.todayScheduleItems
                if !schedule.contains(where: { $0.id == shown.id }) {
                    self.updateCalendarCardInPlace(schedule.first ?? .emptySchedule())
                }
            }
            return
        }

        if CalendarManager.shared.hasAccess {
            CalendarManager.shared.fetchEvents(resetStore: true) { [weak self] in
                guard let self else { return }
                self.presentBestAvailableCalendarCard()
            }
        } else if CalendarManager.shared.authorizationStatus == .notDetermined {
            CalendarManager.shared.requestAccess { [weak self] _ in
                guard let self else { return }
                self.presentBestAvailableCalendarCard()
            }
        } else {
            CalendarManager.shared.fetchEvents(resetStore: true) { [weak self] in
                guard let self else { return }
                self.presentBestAvailableCalendarCard()
            }
        }
    }

    private func presentBestAvailableCalendarCard() {
        if let event = CalendarManager.shared.activeOrNextEvent ?? CalendarManager.shared.todayEvents.first {
            presentCalendarCard(event)
        } else if let reminder = CalendarManager.shared.todayReminders.first {
            presentCalendarCard(reminder)
        } else if CalendarManager.shared.hasAccess {
            presentCalendarCard(.emptySchedule())
        } else {
            presentCalendarCard(.accessRequired())
        }
    }

    private func presentCalendarCard(_ item: CalendarEventItem) {
        let content = NotchState.ContentType.calendarEvent(item)
        if isExpanded {
            dismissTimer?.cancel()
            dismissTimer = nil
            if case .calendarEvent = displayedContent {
                currentAlert = nil
                updateExpandedInPlace(to: content)
                return
            }
            if displayedContent == .emptySquareMenu || currentAlert == .emptySquareMenu {
                ControlCenterManager.shared.exitEditMode()
                windowController?.setKeyFocus(false)
                isExplicitUtilitySession = false
                contentBeforeSquareMenu = nil
                isShowingSpacesSubpanel = false
            }
            currentAlert = nil
            transitionThroughCutout(to: content, expand: true)
        } else {
            expandFromIdleOrCompact(for: content)
        }
    }

    func updateCalendarCardInPlace(_ item: CalendarEventItem) {
        guard isExpanded, case .calendarEvent = displayedContent else { return }
        dismissTimer?.cancel()
        dismissTimer = nil
        currentAlert = nil
        updateExpandedInPlace(to: .calendarEvent(item))
    }

    // MARK: - Hotspot Actions

    func toggleHotspotManager() {
        guard showHotspotBattery else { return }
        if isExpanded {
            if case .hotspot = displayedContent {
                showCompactWings()
                return
            }
            if case .hotspotLowBattery = currentAlert {
                dismissCurrentAlert()
                return
            }
        }

        // Live hardware refresh
        HotspotManager.shared.refreshHotspotState()
        let hotspotToDisplay: HotspotItem
        if let current = HotspotManager.shared.currentHotspot, current.isConnected {
            hotspotToDisplay = current
        } else {
            // ZERO FAKE DATA: Show honest disconnected state with current Wi-Fi network if available!
            hotspotToDisplay = HotspotItem.disconnected(currentWifiSSID: HotspotManager.shared.currentWifiSSID)
        }

        let content = NotchState.ContentType.hotspot(hotspotToDisplay)
        if isExpanded {
            dismissTimer?.cancel()
            dismissTimer = nil
            currentAlert = nil
            if case .hotspot = displayedContent {
                updateExpandedInPlace(to: content)
                return
            }
            if displayedContent == .emptySquareMenu || currentAlert == .emptySquareMenu {
                ControlCenterManager.shared.exitEditMode()
                windowController?.setKeyFocus(false)
                isExplicitUtilitySession = false
                contentBeforeSquareMenu = nil
                isShowingSpacesSubpanel = false
            }
            transitionThroughCutout(to: content, expand: true)
        } else {
            expandFromIdleOrCompact(for: content)
        }
    }

    // MARK: - Shortcuts Dynamic Island Live Activity & HUD

    func presentShortcutExecution(_ item: ShortcutExecutionItem) {
        guard isNotchEnabled && !isScreenLocked else { return }
        if isNotchTemporarilyHidden {
            isNotchTemporarilyHidden = false
        }
        hoverExitTimer?.cancel()
        hoverExitTimer = nil

        let live = NotchState.ContentType.shortcutRunning(item)
        if displayedContent == .emptySquareMenu || currentAlert == .emptySquareMenu {
            ControlCenterManager.shared.exitEditMode()
            windowController?.setKeyFocus(false)
            dismissTimer?.cancel()
            dismissTimer = nil
            withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                currentAlert = nil
            }
            isExplicitUtilitySession = false
            isHovered = false
            contentBeforeSquareMenu = nil
            withAnimation(.spring(response: 0.44, dampingFraction: 0.70)) {
                activeShortcutActivity = live
            }
            updateLiveActivityRetentionTimer(for: live, kind: .shortcut)
            transitionThroughCutout(to: live, expand: false)
        } else {
            handleIncoming(live)
        }
    }

    func completeShortcutExecution(_ item: ShortcutExecutionItem, nextRunning: ShortcutExecutionItem? = nil) {
        liveActivityRetentionTimers[.shortcut]?.cancel()
        liveActivityRetentionTimers[.shortcut] = nil

        withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
            activeShortcutActivity = nextRunning.map { .shortcutRunning($0) }
        }
        guard isNotchEnabled && !isScreenLocked else { return }
        handleIncoming(.shortcutCompleted(item))
    }

    func endShortcutExecution(nextRunning: ShortcutExecutionItem? = nil) {
        if let nextRunning {
            handleIncoming(.shortcutRunning(nextRunning))
        } else {
            endLiveActivity(ofKind: .shortcut)
        }
    }

    func cancelShortcutExecution(id: UUID) {
        ShortcutsWidgetManager.shared.cancelShortcut(id: id)
    }
}
