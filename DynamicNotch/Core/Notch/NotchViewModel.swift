// NotchViewModel.swift
// DynamicNotch / Core / Notch
//
// Central coordinator for all system observers, hover-to-expand interaction,
// and the Priority Queue engine.
//
// 3-State Visibility Rules
// ────────────────────────
// 1. Nothing Active (`activeLiveActivity == nil && currentAlert == nil`):
//    • `hasActiveContent = false`, `isExpanded = false`
//    • Completely invisible behind the physical notch (`hiddenFrame`); zero side
//      icons, zero hover reaction.
//
// 2. LiveActivity Active & Not Hovered (`activeLiveActivity != nil && !isHovered`):
//    • `hasActiveContent = true`, `isExpanded = false`
//    • Compact mode (`compactFrame`): small icons appear on the left and right
//      sides of the physical notch.
//    • Moving the mouse onto the notch expands it (`isExpanded = true`) to show
//      full controls; moving the mouse away collapses it back to compact wings.
//
// 3. Transient Alert Active (`currentAlert != nil`):
//    • `hasActiveContent = true`, `isExpanded = true`
//    • Expands for `defaultDuration` seconds, then returns to Compact mode (if a
//      LiveActivity is active) or hides completely (if nothing is active).

import SwiftUI
import Combine
import AppKit

protocol ObserverLifecycleManaging: AnyObject {
    @MainActor func start()
    @MainActor func stop()
    @MainActor func setPaused(_ paused: Bool)
}

@MainActor
final class NotchViewModel: ObservableObject {

    static private(set) weak var shared: NotchViewModel?

    enum LiveActivityKind: Hashable {
        case nowPlaying, download, timer, externalDrive, calendarEvent, hotspot, screenRecording, shortcut
    }

    // MARK: - Published State

    @Published var state:            NotchState = .idle
    @Published var isNotchVisible:   Bool       = false {
        didSet {
            if isNotchVisible {
                windowController?.ensureWindowVisible()
            }
        }
    }
    @Published var hasActiveContent: Bool       = false
    @Published var isExpanded:       Bool       = false {
        didSet {
            if isExpanded {
                expandedUnmountWorkItem?.cancel()
                expandedUnmountWorkItem = nil
                if !isExpandedContentMounted {
                    isExpandedContentMounted = true
                }
                if !oldValue
                    && hasActiveContent
                    && !isCompactWingsSwappingOut
                    && isNotchVisible
                    && (displayedCompactActivity != nil || isScreenLocked || isLockScreenUnlocking)
                {
                    if !isCompactWingsMounted {
                        isCompactWingsMounted = true
                    }
                    scheduleCompactWingsUnmount(delay: 0.42)
                }
            } else {
                compactUnmountWorkItem?.cancel()
                compactUnmountWorkItem = nil
                if isCompactWingsMounted {
                    isCompactWingsMounted = false
                }
                if oldValue && isExpandedContentMounted {
                    scheduleExpandedContentUnmount(delay: 0.42)
                }
            }
        }
    }
    /// Keeps `NotchContentRouter` mounted only while expanded or during its collapse spring animation (~0.42s).
    @Published var isExpandedContentMounted: Bool = false
    /// Keeps `CompactNotchWingsView` mounted briefly (~0.42s) while compact wings retract during expansion.
    @Published var isCompactWingsMounted: Bool = false
    var isHovered: Bool                       = false
    @Published var isScreenLocked:   Bool       = false
    @Published var isLockScreenUnlocking: Bool  = false
    /// Set to true when an interactive utility card (Quick Note, Scribble, Calendar, etc.) is explicitly opened by hotkey or user action.
    var isExplicitUtilitySession: Bool          = false
    @Published var pillSize:         CGSize     = {
        let screen = ScreenHelper.targetScreen
        return NotchPositionCalculator.hiddenFrame(for: screen).size
    }()
    @Published var expandedContentSize: CGSize  = {
        let screen = ScreenHelper.targetScreen
        return NotchPositionCalculator.compactFrame(for: screen).size
    }()

    var activeScreen: NSScreen {
        ScreenHelper.targetScreen
    }

    /// Retains the active or outgoing expanded card content during collapse animations
    /// so SwiftUI never tears down the view on frame 0 of a dismissal.
    @Published var displayedContent: NotchState.ContentType?

    /// Retains the active or outgoing compact wing LiveActivity or Compact Alert during
    /// retraction into the physical notch so side icons smoothly scale and slide inward.
    @Published var displayedCompactActivity: NotchState.ContentType?

    /// True while an existing compact wing item is smoothly retracting into the physical notch
    /// before a new compact item's wings emerge.
    @Published var isCompactWingsSwappingOut: Bool = false

    @Published var activeNowPlaying:     NotchState.ContentType?
    @Published var activeDownload:       NotchState.ContentType?
    @Published var activeTimerActivity:  NotchState.ContentType?
    @Published var activeExternalDriveActivity: NotchState.ContentType?
    @Published var activeCalendarActivity: NotchState.ContentType?
    @Published var activeHotspotActivity: NotchState.ContentType?
    @Published var activeScreenRecordingActivity: NotchState.ContentType?
    @Published var activeShortcutActivity: NotchState.ContentType?

    // MARK: - System Observers

    let mediaObserver           = MediaObserver(autoStart: false)
    let batteryObserver         = BatteryObserver()
    let bluetoothObserver       = BluetoothObserver(autoStart: false)
    let networkObserver         = NetworkObserver(autoStart: false)
    let downloadObserver        = DownloadObserver(autoStart: false)
    let volumeObserver          = VolumeObserver()
    let focusObserver           = FocusObserver(autoStart: false)
    let screenRecordingObserver = ScreenRecordingObserver(autoStart: false)
    let timerObserver           = TimerObserver(autoStart: false)
    let clipboardObserver       = ClipboardObserver(autoStart: false)
    let lockScreenObserver      = LockScreenObserver()
    let brightnessObserver      = BrightnessObserver(autoStart: false)
    let keyboardBrightnessObserver = KeyboardBrightnessObserver(autoStart: false)
    let screenshotObserver      = ScreenshotObserver(autoStart: false)

    // MARK: - Window Controller (weak to break retain cycle)

    weak var windowController: NotchWindowController?
    var onOpenSettings: (() -> Void)?

    // MARK: - Priority Queue & Satellite Orb State

    /// Toggled when the user drags the satellite orb towards the center to swap primary & secondary activities
    @Published var isLiveActivitySwapped: Bool = false

    /// Rotational cycle index for concurrent LiveActivities across Main Notch (0), Right Orb (1), and Left Orb (2)
    @Published var liveActivityCycleIndex: Int = 0

    /// Ephemeral alert actively displayed in the Left Satellite Orb during an overlap collision
    @Published var leftSatelliteAlert: NotchState.ContentType? = nil
    var leftSatelliteDismissTimer: AnyCancellable? = nil

    /// Ephemeral alert actively displayed in the Right Satellite Orb
    @Published var rightSatelliteAlert: NotchState.ContentType? = nil
    var rightSatelliteDismissTimer: AnyCancellable? = nil

    var priorityQueue = AlertPriorityQueue()
    @Published var currentAlert: NotchState.ContentType?
    var dismissTimer: AnyCancellable?
    var hoverExitTimer: AnyCancellable?
    var cleanupWorkItem: DispatchWorkItem?
    var compactSwapWorkItem: DispatchWorkItem?
    var expandedUnmountWorkItem: DispatchWorkItem?
    var compactUnmountWorkItem: DispatchWorkItem?
    var pendingTransitionTarget: NotchState.ContentType?
    var pendingTransitionExpand: Bool = false
    var alertTriggeredWhileExpanded: Bool = false
    var liveActivityRetentionTimers: [LiveActivityKind: DispatchWorkItem] = [:]
    var cancellables = Set<AnyCancellable>()
    var isSystemDisplayAsleep: Bool = false
    var hasStartedStage1Services: Bool = false
    var hasStartedStage2Services: Bool = false
    var isShuttingDown: Bool = false
    var stage1StartupWorkItem: DispatchWorkItem?
    var stage2StartupWorkItem: DispatchWorkItem?
    var deferredPromotionWorkItem: DispatchWorkItem?

    // MARK: - Window Coordination, Interaction & Feature State

    @Published var activeOnboardingStep: OnboardingStep? = nil
    @Published var isMenuBarDodging: Bool = false
    var menuBarUndodgeWorkItem: DispatchWorkItem? = nil
    @Published var isScreenTransferring: Bool = false
    @Published var isMissionControlSuspended: Bool = false
    var wasShowingCameraMirrorBeforeMissionControl: Bool = false
    @Published var isNotchTemporarilyHidden: Bool = false

    var contentBeforeSquareMenu: NotchState.ContentType?
    @Published var isShowingSpacesSubpanel: Bool = false {
        didSet {
            guard oldValue != isShowingSpacesSubpanel,
                  isExpanded,
                  displayedContent == .emptySquareMenu else { return }
            refreshSquareMenuBounds(animated: true)
        }
    }

    var isInteractingWithControl: Bool = false
    var isHoveringSlider: Bool = false
    var isAdjustingControlCenterSlider: Bool = false
    var controlCenterSliderCooldownUntil: Date = .distantPast
    var isAdjustingNowPlayingVolume: Bool = false
    var nowPlayingVolumeCooldownUntil: Date = .distantPast
    /// `true` while the cursor is directly over an active scrollable or drawable child region.
    var isHoveringInteractiveScrollZone: Bool = false
    var controlInteractionDebounceWorkItem: DispatchWorkItem?

    var simulatedMusicTrackIndex = 0
    var simulatedMuteState = false
    var simulatedFocusState = false
    var simulatedDownloadStep = 0

    var currentVisibleContent: NotchState.ContentType? {
        guard hasActiveContent else { return nil }
        return isExpanded ? displayedContent : (displayedCompactActivity ?? activeLiveActivity)
    }

    // MARK: - UserDefaults Preferences (Backed by NotchSettingsStore)

    let settingsStore = NotchSettingsStore()

    var isNotchEnabled: Bool { settingsStore.isNotchEnabled }
    var showNowPlaying: Bool { settingsStore.showNowPlaying }
    var showBattery: Bool { settingsStore.showBattery }
    var showBluetooth: Bool { settingsStore.showBluetooth }
    var showVolume: Bool { settingsStore.showVolume }
    var showBrightness: Bool { settingsStore.showBrightness }
    var showDownloads: Bool { settingsStore.showDownloads }
    var showTimer: Bool { settingsStore.showTimer }
    var showClipboard: Bool { settingsStore.showClipboard }
    var widthMultiplier: CGFloat { settingsStore.widthMultiplier }
    var selectedExpandAnimation: Animation { settingsStore.expandAnimation }
    var selectedCollapseAnimation: Animation { settingsStore.collapseAnimation }

    var showScreenshots: Bool {
        get { settingsStore.showScreenshots }
        set {
            guard settingsStore.setShowScreenshots(newValue) else { return }
            objectWillChange.send()
            syncObserverLifecycles()
        }
    }
    var showKeyboardBrightness: Bool {
        get { settingsStore.showKeyboardBrightness }
        set {
            guard settingsStore.setShowKeyboardBrightness(newValue) else { return }
            objectWillChange.send()
            syncObserverLifecycles()
        }
    }
    var showExternalDrives: Bool {
        get { settingsStore.showExternalDrives }
        set {
            guard settingsStore.setShowExternalDrives(newValue) else { return }
            objectWillChange.send()
            syncObserverLifecycles()
        }
    }
    var showCalendarEvents: Bool {
        get { settingsStore.showCalendarEvents }
        set {
            guard settingsStore.setShowCalendarEvents(newValue) else { return }
            objectWillChange.send()
            syncObserverLifecycles()
        }
    }
    var showHotspotBattery: Bool {
        get { settingsStore.showHotspotBattery }
        set {
            guard settingsStore.setShowHotspotBattery(newValue) else { return }
            objectWillChange.send()
            syncObserverLifecycles()
        }
    }

    // MARK: - Init

    init() {
        Self.shared = self
        reloadPreferencesFromUserDefaults(triggerLifecycleSync: false)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.reloadPreferencesFromUserDefaults()
            }
            .store(in: &cancellables)

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.publisher(for: NSWorkspace.screensDidSleepNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.isSystemDisplayAsleep = true
                self.syncObserverPauseStates()
            }
            .store(in: &cancellables)

        wsCenter.publisher(for: NSWorkspace.screensDidWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.isSystemDisplayAsleep = false
                self.syncObserverPauseStates()
            }
            .store(in: &cancellables)

        if !NotchOnboardingManager.shared.hasSeenOnboarding {
            activeOnboardingStep = .welcome
            currentAlert = .onboarding(.welcome)
        } else {
            currentAlert = .welcomeGreeting
        }
        bindCriticalObservers()
        syncObserverLifecycles()
    }

    /// Launches deferred non-critical observers in two staged phases after the first RunLoop frame:
    /// Stage 1 binds lightweight HUD/UX hardware monitors right after first paint, and
    /// Stage 2 starts heavier media, file/folder indexing, calendar, hotspot, and network observers.
    func startDeferredServices() {
        guard !isShuttingDown, !hasStartedStage1Services, stage1StartupWorkItem == nil else { return }

        let stage1 = DispatchWorkItem { [weak self] in
            guard let self, !self.isShuttingDown, !self.hasStartedStage1Services else { return }
            self.stage1StartupWorkItem = nil
            self.hasStartedStage1Services = true
            self.bindStage1Observers()
            self.syncObserverLifecycles()
        }
        stage1StartupWorkItem = stage1
        DispatchQueue.main.async(execute: stage1)

        guard !hasStartedStage2Services, stage2StartupWorkItem == nil else { return }
        let stage2 = DispatchWorkItem { [weak self] in
            guard let self, !self.isShuttingDown, !self.hasStartedStage2Services else { return }
            self.stage2StartupWorkItem = nil
            self.hasStartedStage2Services = true
            self.bindStage2Observers()
            self.syncObserverLifecycles()
            TempFileJanitor.pruneStaleFilesAsync()
        }
        stage2StartupWorkItem = stage2
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: stage2)
    }

    deinit {
        stage1StartupWorkItem?.cancel()
        stage2StartupWorkItem?.cancel()
        dismissTimer?.cancel()
        hoverExitTimer?.cancel()
        leftSatelliteDismissTimer?.cancel()
        rightSatelliteDismissTimer?.cancel()
        cleanupWorkItem?.cancel()
        compactSwapWorkItem?.cancel()
        expandedUnmountWorkItem?.cancel()
        compactUnmountWorkItem?.cancel()
        for timer in liveActivityRetentionTimers.values {
            timer.cancel()
        }
        cancellables.removeAll()
    }
}
