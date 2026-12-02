// NotchWindowController.swift
// DynamicNotch / Core / Window
//
// Owns and manages the single borderless NSWindow that overlays the notch area.
//
// 3-State Lifecycle
// ─────────────────
// 1. Completely Hidden (`hideToIdle()`):
//    • No LiveActivity and no Alert is active.
//    • `window.ignoresMouseEvents = true` and hover tracking is disabled so
//      nothing appears or reacts when the user moves the cursor near the notch.
// 2. Compact Wing Mode (`showCompact()`):
//    • A LiveActivity (Now Playing / Download) is active.
//    • Small icons appear on the left and right sides of the physical notch.
//    • Hover tracking is active: hovering expands the notch to show controls.
// 3. Expanded Mode (`expand(to:)`):
//    • Triggered by hovering over an active Compact LiveActivity or by an Alert.

import AppKit
import SwiftUI

final class NotchHostingView<Content: View>: NSHostingView<Content> {

    var onMouseEntered: ((NSEvent) -> Void)?
    var onMouseExited: ((NSEvent) -> Void)?

    private var trackingArea: NSTrackingArea?

    required init(rootView: Content) {
        super.init(rootView: rootView)
        self.sizingOptions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var safeAreaInsets: NSEdgeInsets {
        NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onMouseEntered?(event)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onMouseExited?(event)
    }
}

final class NotchPanel: NSPanel {
    var allowsKeyWindow: Bool = false

    override var canBecomeKey: Bool { allowsKeyWindow }
    override var canBecomeMain: Bool { allowsKeyWindow }
    override var acceptsFirstResponder: Bool { true }

    override var isMovable: Bool {
        get { false }
        set {}
    }

    override var isMovableByWindowBackground: Bool {
        get { false }
        set {}
    }
}


@MainActor
final class NotchWindowController: NSObject {

    // MARK: - Properties

    var window: NotchPanel!
    weak var viewModel: NotchViewModel?

    var globalMouseMonitor: Any?
    var localMouseMonitor: Any?
    var scrollLocalMonitor: Any?
    var globalKeyMonitor: Any?
    var localKeyMonitor: Any?
    var isMouseInside: Bool = false
    var isWindowExpanded: Bool = false
    var isInteractive: Bool = false
    var isScreenLocked: Bool = false
    var idleHoverDwellWorkItem: DispatchWorkItem?

    var activePillSize: CGSize = .zero
    var hoverRetentionSize: CGSize = .zero
    var collapseCanvasWorkItem: DispatchWorkItem?
    var orderOutWorkItem: DispatchWorkItem?
    var isWindowOrderedIn: Bool = false
    var transitionGraceDeadline: Date = .distantPast

    /// Grants a grace period during which the cursor temporarily resting outside the new card
    /// border will not trigger a premature mouse-exit or watchdog collapse.
    func grantTransitionGrace(duration: TimeInterval = 1.8) {
        transitionGraceDeadline = max(transitionGraceDeadline, Date().addingTimeInterval(duration))
    }

    /// Whether an active transition grace period is currently shielding against false exits.
    var isWithinTransitionGrace: Bool {
        Date() < transitionGraceDeadline
    }

    var accumulatedScrollX: CGFloat = 0.0
    var accumulatedScrollY: CGFloat = 0.0
    var isHorizontalSwipeTriggered: Bool = false
    var lastProcessedEventTimestamp: TimeInterval = 0

    let overshootHorizontalMargin: CGFloat = 36.0
    let overshootBottomMargin:     CGFloat = 24.0

    var expandedWatchdogTimer: Timer?
    var interactiveOutsideSince: Date?
    var hasEnteredInteractiveCard: Bool = false

    var isMissionControlPresenting: Bool = false
    private var lastMissionControlCheckTime: TimeInterval = 0
    private var cachedMissionControlState: Bool = false
    private var missionControlMonitorTimer: Timer?
    private var missionControlEnterGraceDeadline: TimeInterval = 0

    var isTransferringScreen: Bool = false
    var pendingScreenCandidate: NSScreen?
    var screenTransferTimer: Timer?

    /// Fast, throttled check for Mission Control active state, syncing transitions automatically.
    func isMissionControlActive() -> Bool {
        let now = CACurrentMediaTime()
        let ttl: TimeInterval = isMissionControlPresenting ? 0.08 : 0.25
        if now - lastMissionControlCheckTime < ttl {
            return cachedMissionControlState
        }
        lastMissionControlCheckTime = now
        let active = SkyLightSpaceBridge.shared.isMissionControlActive()
        cachedMissionControlState = active
        if active != isMissionControlPresenting {
            setMissionControlPresenting(active)
        }
        return cachedMissionControlState
    }

    // MARK: - Init / Deinit

    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel
        super.init()
        ScreenHelper.ensureScreenObserverRegistered()
        setupWindow(viewModel: viewModel)
        setupMouseHoverMonitors()
        observeScreenChanges()
    }

    deinit {
        idleHoverDwellWorkItem?.cancel()
        expandedWatchdogTimer?.invalidate()
        missionControlMonitorTimer?.invalidate()
        collapseCanvasWorkItem?.cancel()
        orderOutWorkItem?.cancel()
        screenTransferTimer?.invalidate()
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor  { NSEvent.removeMonitor(localMouseMonitor) }
        if let scrollLocalMonitor { NSEvent.removeMonitor(scrollLocalMonitor) }
        if let globalKeyMonitor   { NSEvent.removeMonitor(globalKeyMonitor) }
        if let localKeyMonitor    { NSEvent.removeMonitor(localKeyMonitor) }
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    // MARK: - Window Setup

    private func setupWindow(viewModel: NotchViewModel) {
        let screen = ScreenHelper.targetScreen

        let canvasFrame = NotchPositionCalculator.fixedCanvasFrame(for: screen)
        activePillSize  = NotchPositionCalculator.hiddenFrame(for: screen).size

        window = NotchPanel(
            contentRect: canvasFrame,
            styleMask:   [.borderless, .nonactivatingPanel],
            backing:     .buffered,
            defer:       false,
            screen:      screen
        )

        window.isFloatingPanel             = true
        window.becomesKeyOnlyIfNeeded      = true
        window.isMovable                   = false
        window.isMovableByWindowBackground = false
        window.level                       = NSWindow.Level(
            rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) + 1
        )

        window.backgroundColor         = .clear
        window.isOpaque                = false
        window.hasShadow               = false
        window.ignoresMouseEvents      = true   // Pass-through whenever cursor is outside active pill!
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed    = false
        window.canHide                 = true
        window.hidesOnDeactivate       = false
        window.collectionBehavior      = [
            .canJoinAllSpaces,
            .stationary,
            .transient,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]

        let rootView = NotchContainerView(viewModel: viewModel)
        let hostingView = NotchHostingView(rootView: rootView)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.onMouseEntered = { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleTrackedMouseEvent(event)
            }
        }
        hostingView.onMouseExited = { [weak self] event in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                let mouseLoc = NSEvent.mouseLocation
                let screen = ScreenHelper.targetScreen
                let clickHitRect = self.effectiveClickHitRect(for: screen)
                let isInsideCard = clickHitRect.contains(mouseLoc)

                let isInsideCorridor: Bool
                if self.isWithinTransitionGrace && self.hoverRetentionSize != .zero {
                    let retentionEnvelope = CGSize(
                        width: max(self.activePillSize.width, self.hoverRetentionSize.width),
                        height: max(self.activePillSize.height, self.hoverRetentionSize.height)
                    )
                    isInsideCorridor = NotchPositionCalculator.expandedFrame(
                        size: retentionEnvelope,
                        screen: screen
                    ).insetBy(dx: -18, dy: -18).contains(mouseLoc)
                } else {
                    isInsideCorridor = false
                }

                if !isInsideCard && !isInsideCorridor {
                    if self.viewModel?.isHoveringSlider == true {
                        self.viewModel?.isHoveringSlider = false
                    }
                    if self.isMouseInside {
                        self.isMouseInside = false
                        self.hoverRetentionSize = .zero
                        self.transitionGraceDeadline = .distantPast
                        self.window.ignoresMouseEvents = true
                        self.viewModel?.setHovered(false)
                    }
                }
            }
        }
        window.contentView = hostingView
        if viewModel.isNotchVisible || viewModel.hasActiveContent || viewModel.currentAlert != nil {
            ensureWindowVisible()
        } else {
            isWindowOrderedIn = false
        }
    }

    private var shouldKeepWindowVisible: Bool {
        isWindowOrderedIn
            || isInteractive
            || isWindowExpanded
            || isScreenLocked
            || viewModel?.hasActiveContent == true
            || viewModel?.isNotchVisible == true
    }

    /// Orders the backing panel into view and cancels any pending idle order-out so SwiftUI
    /// renders into an active backing store with zero appear lag.
    func ensureWindowVisible() {
        orderOutWorkItem?.cancel()
        orderOutWorkItem = nil
        guard let window else { return }
        if !isWindowOrderedIn || !window.isVisible {
            window.orderFrontRegardless()
            pinWindowAcrossDesktops()
            isWindowOrderedIn = true
        }
    }

    /// Orders the window out after the collapse fade completes so WindowServer releases
    /// the idle backing store IOSurface VRAM (~24–36 MB) while global hover detection remains live.
    private func scheduleIdleOrderOut(after delay: TimeInterval = 0.60) {
        orderOutWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.orderOutWorkItem = nil
            guard !self.isInteractive,
                  !self.isWindowExpanded,
                  !self.isScreenLocked,
                  !self.isTransferringScreen,
                  self.viewModel?.hasActiveContent != true,
                  self.viewModel?.isNotchVisible != true else { return }
            self.window.orderOut(nil)
            self.isWindowOrderedIn = false
        }
        orderOutWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Pins the notch panel into a window-server level space so it behaves like a fixed system
    /// element: it never slides with desktop-switch animations and is simply "there" on every desktop.
    func pinWindowAcrossDesktops() {
        guard let window, window.windowNumber > 0 else { return }
        SkyLightSpaceBridge.shared.attachToLockScreenSpace(windowNumber: window.windowNumber)
    }

    // MARK: - 3-State Canvas Transitions (Zero window.setFrame Calls!)

    /// Called at the start of Phase 1 when shrinking the current menu/wings into the physical notch
    /// before emerging the next action. Preserves the current hover envelope so the temporary
    /// retraction into `hiddenSize` does not trigger a false mouse-exit event.
    func beginRetractTransition() {
        ensureWindowVisible()
        let screen = ScreenHelper.targetScreen
        collapseCanvasWorkItem?.cancel()
        collapseCanvasWorkItem = nil

        grantTransitionGrace(duration: 1.8)

        if isMouseInside {
            hoverRetentionSize = CGSize(
                width: max(hoverRetentionSize.width, activePillSize.width),
                height: max(hoverRetentionSize.height, activePillSize.height)
            )
        }
        isInteractive    = true
        isWindowExpanded = false
        activePillSize   = NotchPositionCalculator.hiddenFrame(for: screen).size
        evaluateMouseHover()
    }

    /// State 3: Expand to full interactive card.
    func expand(
        to size: CGSize,
        preserveHoverRetention: Bool = false,
        transitionGrace: TimeInterval = 0.0,
        completion: (() -> Void)? = nil
    ) {
        ensureWindowVisible()
        collapseCanvasWorkItem?.cancel()
        collapseCanvasWorkItem = nil

        if transitionGrace > 0 {
            grantTransitionGrace(duration: transitionGrace)
        }

        if (preserveHoverRetention && isWithinTransitionGrace) || (isWithinTransitionGrace && hoverRetentionSize != .zero) {
            hoverRetentionSize = CGSize(
                width: max(hoverRetentionSize.width, max(activePillSize.width, size.width)),
                height: max(hoverRetentionSize.height, max(activePillSize.height, size.height))
            )
        } else {
            hoverRetentionSize = .zero
        }

        isInteractive    = true
        isWindowExpanded = true
        activePillSize   = size
        let screen = ScreenHelper.targetScreen
        let mouseLoc = NSEvent.mouseLocation
        let clickHitRect = effectiveClickHitRect(for: screen)
        let isInside = clickHitRect.contains(mouseLoc)
        hasEnteredInteractiveCard = isInside
        isMouseInside = isInside
        if isInside {
            window.ignoresMouseEvents = false
        }
        startExpandedWatchdog()
        completion?()
    }

    /// Seamlessly updates hit-test bounds while the Control Center expands/shrinks live (single-page resize/add/edit).
    func updateExpandedSize(to size: CGSize) {
        guard isInteractive, isWindowExpanded else { return }
        activePillSize = size
        if isWithinTransitionGrace {
            hoverRetentionSize = CGSize(
                width: max(hoverRetentionSize.width, size.width),
                height: max(hoverRetentionSize.height, size.height)
            )
        } else {
            hoverRetentionSize = .zero
        }
        let screen = ScreenHelper.targetScreen
        let mouseLoc = NSEvent.mouseLocation
        let isInside = effectiveClickHitRect(for: screen).contains(mouseLoc)
        if isInside {
            isMouseInside = true
            hasEnteredInteractiveCard = true
            window.ignoresMouseEvents = false
        }
    }

    /// State 2: Show compact side wings (LiveActivity or compact alert active, mouse not hovering).
    func collapseToCompact(completion: (() -> Void)? = nil) {
        ensureWindowVisible()
        let screen = ScreenHelper.targetScreen
        stopExpandedWatchdog()
        idleHoverDwellWorkItem?.cancel()
        idleHoverDwellWorkItem = nil
        collapseCanvasWorkItem?.cancel()
        collapseCanvasWorkItem = nil

        interactiveOutsideSince = nil
        hasEnteredInteractiveCard = false
        transitionGraceDeadline = .distantPast
        hoverRetentionSize = .zero
        isInteractive      = true
        isWindowExpanded   = false
        isMouseInside      = false
        activePillSize     = NotchPositionCalculator.compactFrame(for: screen).size
        evaluateMouseHover()
        completion?()
    }

    /// State 1: Hide completely behind the physical notch (no active action).
    func hideToIdle(completion: (() -> Void)? = nil) {
        let screen = ScreenHelper.targetScreen
        stopExpandedWatchdog()
        idleHoverDwellWorkItem?.cancel()
        idleHoverDwellWorkItem = nil
        collapseCanvasWorkItem?.cancel()
        collapseCanvasWorkItem = nil

        interactiveOutsideSince   = nil
        hasEnteredInteractiveCard = false
        transitionGraceDeadline   = .distantPast
        hoverRetentionSize        = .zero
        isInteractive             = false
        isWindowExpanded          = false
        isMouseInside             = false
        window.ignoresMouseEvents = true
        activePillSize            = NotchPositionCalculator.hiddenFrame(for: screen).size
        scheduleIdleOrderOut(after: 0.60)
        completion?()
    }

    /// Toggles whether the floating notch panel can receive key focus for text/keyboard inputs.
    func setKeyFocus(_ enabled: Bool) {
        guard let panel = window else { return }
        if enabled {
            ensureWindowVisible()
            panel.allowsKeyWindow = true
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.allowsKeyWindow = false
            panel.resignKey()
        }
    }

    // MARK: - Lock Screen Handling

    func onScreenLocked() {
        viewModel?.collapseToIdleOrCompact()

        isScreenLocked = true
        isMouseInside = false
        hoverRetentionSize = .zero
        window.ignoresMouseEvents = true
        ensureWindowVisible()

        // Re-order front over loginwindow shield during and after space transition
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self, self.isScreenLocked else { return }
            SkyLightSpaceBridge.shared.attachToLockScreenSpace(windowNumber: self.window.windowNumber)
            self.window.orderFrontRegardless()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.isScreenLocked else { return }
            SkyLightSpaceBridge.shared.attachToLockScreenSpace(windowNumber: self.window.windowNumber)
            self.window.orderFrontRegardless()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.50) { [weak self] in
            guard let self, self.isScreenLocked else { return }
            SkyLightSpaceBridge.shared.attachToLockScreenSpace(windowNumber: self.window.windowNumber)
            self.window.orderFrontRegardless()
        }
    }

    func onScreenUnlocked() {
        isScreenLocked = false
        if shouldKeepWindowVisible {
            ensureWindowVisible()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
                guard let self, self.shouldKeepWindowVisible else { return }
                self.window.orderFrontRegardless()
                self.evaluateMouseHover()
            }
        } else {
            evaluateMouseHover()
        }
    }

    // MARK: - Screen & Space Change Observers

    private func observeScreenChanges() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name:     NSApplication.didChangeScreenParametersNotification,
            object:   nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name:     .notchPresentationModeChanged,
            object:   nil
        )

        // macOS Active Space / Desktop Change
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceChanged),
            name:     NSWorkspace.activeSpaceDidChangeNotification,
            object:   nil
        )

        // Distributed Mission Control / Exposé Notifications
        let exposeEnterNames = [
            "com.apple.expose.front",
            "com.apple.expose.awake",
            "com.apple.expose.enter",
            "com.apple.dock.missioncontrol",
            "com.apple.showdesktop.enter"
        ]
        for name in exposeEnterNames {
            DistributedNotificationCenter.default().addObserver(
                self,
                selector: #selector(missionControlEnterReceived),
                name:     NSNotification.Name(name),
                object:   nil
            )
        }

        let exposeExitNames = [
            "com.apple.expose.exit",
            "com.apple.showdesktop.exit"
        ]
        for name in exposeExitNames {
            DistributedNotificationCenter.default().addObserver(
                self,
                selector: #selector(missionControlExitReceived),
                name:     NSNotification.Name(name),
                object:   nil
            )
        }
    }

    private func startMissionControlMonitor() {
        guard isMissionControlPresenting else {
            stopMissionControlMonitor()
            return
        }
        missionControlMonitorTimer?.invalidate()
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollMissionControlState()
            }
        }
        timer.tolerance = 0.04
        RunLoop.main.add(timer, forMode: .common)
        missionControlMonitorTimer = timer
    }

    private func stopMissionControlMonitor() {
        missionControlMonitorTimer?.invalidate()
        missionControlMonitorTimer = nil
    }

    private func pollMissionControlState() {
        guard !isScreenLocked else { return }
        let now = CACurrentMediaTime()
        let active = SkyLightSpaceBridge.shared.isMissionControlActive()
        if !active && isMissionControlPresenting && now < missionControlEnterGraceDeadline {
            return
        }
        lastMissionControlCheckTime = now
        cachedMissionControlState = active
        if active != isMissionControlPresenting {
            setMissionControlPresenting(active)
        }
    }

    func notifyMissionControlLaunching() {
        missionControlEnterGraceDeadline = CACurrentMediaTime() + 0.55
        setMissionControlPresenting(true)
    }

    private func setMissionControlPresenting(_ presenting: Bool) {
        guard presenting != isMissionControlPresenting else { return }
        isMissionControlPresenting = presenting
        cachedMissionControlState = presenting

        if presenting {
            startMissionControlMonitor()
            missionControlEnterGraceDeadline = max(missionControlEnterGraceDeadline, CACurrentMediaTime() + 0.35)
            idleHoverDwellWorkItem?.cancel()
            idleHoverDwellWorkItem = nil
            stopExpandedWatchdog()
            setKeyFocus(false)
            window.ignoresMouseEvents = true
            isMouseInside = false
            hoverRetentionSize = .zero
            transitionGraceDeadline = .distantPast
            viewModel?.onMissionControlEntered()
        } else {
            stopMissionControlMonitor()
            if shouldKeepWindowVisible {
                window.orderFrontRegardless()
                pinWindowAcrossDesktops()
            }
            viewModel?.onMissionControlExited()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.evaluateMouseHover()
            }
        }
    }

    @objc private func activeSpaceChanged() {
        MainActor.assumeIsolated {
            // Keep active panels pinned across desktops without re-allocating idle VRAM on empty spaces.
            if self.shouldKeepWindowVisible {
                self.window.orderFrontRegardless()
                self.pinWindowAcrossDesktops()
            }
            self.pollMissionControlState()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.pollMissionControlState()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
                self?.pollMissionControlState()
            }
            guard !self.isMissionControlPresenting,
                  let vm = self.viewModel,
                  vm.isExpanded else { return }
            if !vm.isShowingOnboardingOrGreeting && vm.displayedContent != .cameraMirror && vm.currentAlert != .cameraMirror {
                vm.collapseToIdleOrCompact()
            }
        }
    }

    @objc private func missionControlEnterReceived() {
        MainActor.assumeIsolated {
            self.setMissionControlPresenting(true)
        }
    }

    @objc private func missionControlExitReceived() {
        MainActor.assumeIsolated {
            self.setMissionControlPresenting(false)
        }
    }

    @objc func screenParametersChanged() {
        NotchPositionCalculator.refreshCachedSettings()
        ScreenHelper.refreshTargetScreen()
        let screen = ScreenHelper.targetScreen
        let canvasFrame = NotchPositionCalculator.fixedCanvasFrame(for: screen)
        if window.frame != canvasFrame {
            window.setFrame(canvasFrame, display: shouldKeepWindowVisible)
        }
        if shouldKeepWindowVisible {
            window.orderFrontRegardless()
        }
        if !isInteractive {
            activePillSize = NotchPositionCalculator.hiddenFrame(for: screen).size
        } else if !isWindowExpanded {
            activePillSize = NotchPositionCalculator.compactFrame(for: screen).size
        }
        evaluateMouseHover()
    }
}

extension Notification.Name {
    static let notchPresentationModeChanged = Notification.Name("notchPresentationModeChanged")
}
