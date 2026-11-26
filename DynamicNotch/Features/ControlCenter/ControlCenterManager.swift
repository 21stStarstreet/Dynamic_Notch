//
//  ControlCenterManager.swift
//  DynamicNotch
//
//  State manager, persistence, v1->v2 migration, and action dispatcher
//  for the iOS 26 Liquid Glass Control Center inside DynamicNotch.
//

import SwiftUI
import AppKit
import Combine
import ApplicationServices
import IOKit.pwr_mgt
import ObjectiveC.runtime

@MainActor
final class ControlCenterManager: ObservableObject {

    static let shared = ControlCenterManager()

    // MARK: - Persistence Keys

    private let layoutStorageKey = "DynamicNotch_controlCenterLayout_v3_landscape"
    private let migrationDoneKey = "DynamicNotch_controlCenterMigrationDone_v3_landscape"
    private let blackIconBackgroundsKey = "DynamicNotch_controlCenterBlackIconBg_v1"

    // Legacy QuickActionManager keys (non-destructive read during v1 -> v2 migration)
    private let legacyRadialSlotsKey = "DynamicNotch_quickActionRadialSlots_v1"
    private let legacyCenterSlotKey = "DynamicNotch_quickActionCenterSlot_v1"

    // MARK: - Published State

    @Published var items: [ControlCenterItem] = []

    @Published var useBlackIconBackgrounds: Bool = {
        let key = "DynamicNotch_controlCenterBlackIconBg_v1"
        if UserDefaults.standard.object(forKey: key) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: key)
    }() {
        didSet {
            UserDefaults.standard.set(useBlackIconBackgrounds, forKey: blackIconBackgroundsKey)
        }
    }

    private var pendingBoundsRefreshWorkItem: DispatchWorkItem?

    private func scheduleBoundsRefresh() {
        pendingBoundsRefreshWorkItem?.cancel()
        let item = DispatchWorkItem {
            NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        }
        pendingBoundsRefreshWorkItem = item
        DispatchQueue.main.async(execute: item)
    }

    @Published var isEditMode: Bool = false {
        didSet {
            guard oldValue != isEditMode else { return }
            if !isEditMode {
                isCatalogPresented = false
                selectedItemID = nil
                isDraggingOrResizing = false
            }
            scheduleBoundsRefresh()
        }
    }

    @Published var isCatalogPresented: Bool = false {
        didSet {
            guard oldValue != isCatalogPresented else { return }
            scheduleBoundsRefresh()
        }
    }

    @Published var selectedItemID: UUID? = nil
    @Published var isDraggingOrResizing: Bool = false
    @Published var previewMinimumRowCount: Int = 0

    /// Non-nil while user drags an internal Volume/Brightness/Keyboard slider inside Control Center.
    @Published var activeSliderModule: ControlModuleKind? = nil

    /// True while an AppKit context menu (`Boyut Değiştir`, etc.) is open inside Control Center.
    @Published var isMenuTracking: Bool = false

    private var menuTrackingTokens: [NSObjectProtocol] = []
    private var isTogglingFocus: Bool = false

    var isBusyEditing: Bool {
        isEditMode || isCatalogPresented || isDraggingOrResizing
    }

    // MARK: - Default 6x3 Landscape Notch Control Center Preset

    static var defaultItems: [ControlCenterItem] {
        [
            // Rows 0..1 Left (cols 0..2): Large Media Player (3x2)
            ControlCenterItem(kind: .mediaPlayer, col: 0, row: 0, size: .w3h2),

            // Row 0 Right (cols 3..5): Timer (1x1) + Notes (1x1) + Reminders (1x1)
            ControlCenterItem(kind: .timer, col: 3, row: 0, size: .w1h1),
            ControlCenterItem(kind: .notes, col: 4, row: 0, size: .w1h1),
            ControlCenterItem(kind: .reminders, col: 5, row: 0, size: .w1h1),

            // Row 1 Right (cols 3..5): Screenshot OCR (1x1) + Mirror (1x1) + Live Calendar (1x1)
            ControlCenterItem(kind: .screenshotOCR, col: 3, row: 1, size: .w1h1),
            ControlCenterItem(kind: .mirror, col: 4, row: 1, size: .w1h1),
            ControlCenterItem(kind: .calendar, col: 5, row: 1, size: .w1h1),

            // Row 2 (cols 0..5): Spaces (2x1) + Clipboard (2x1) + Volume Slider (2x1)
            ControlCenterItem(kind: .spaces, col: 0, row: 2, size: .w2h1),
            ControlCenterItem(kind: .clipboard, col: 2, row: 2, size: .w2h1),
            ControlCenterItem(kind: .volumeSlider, col: 4, row: 2, size: .w2h1)
        ]
    }

    // MARK: - Init

    private init() {
        loadLayout()
        setupMenuTrackingObservers()
    }

    deinit {
        for token in menuTrackingTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    private func setupMenuTrackingObservers() {
        let beginToken = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard NotchViewModel.shared?.displayedContent == .emptySquareMenu else { return }
                self?.isMenuTracking = true
            }
        }

        let endToken = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isMenuTracking = false
            }
        }

        menuTrackingTokens = [beginToken, endToken]
    }

    // MARK: - Persistence & v1 -> v2 Migration

    func loadLayout() {
        let defaults = UserDefaults.standard

        if let data = defaults.data(forKey: layoutStorageKey),
           let decoded = try? JSONDecoder().decode([ControlCenterItem].self, from: data),
           !decoded.isEmpty {
            self.items = ControlGridLayoutEngine.normalize(decoded)
            return
        }

        defaults.set(true, forKey: migrationDoneKey)
        self.items = Self.defaultItems
        saveLayout()
    }

    private func buildMigratedLayoutFromV1() -> [ControlCenterItem]? {
        let defaults = UserDefaults.standard
        let storedRadial = defaults.stringArray(forKey: legacyRadialSlotsKey)
        let storedCenter = defaults.string(forKey: legacyCenterSlotKey)
        guard storedRadial != nil || storedCenter != nil else { return nil }

        // Start from iOS 26 core top block (rows 0..3)
        var migrated: [ControlCenterItem] = [
            ControlCenterItem(kind: .mediaPlayer, col: 0, row: 0, size: .w2h2),
            ControlCenterItem(kind: .connectivityCluster, col: 2, row: 0, size: .w2h2),
            ControlCenterItem(kind: .volumeSlider, col: 0, row: 2, size: .w1h2),
            ControlCenterItem(kind: .brightnessSlider, col: 1, row: 2, size: .w1h2),
            ControlCenterItem(kind: .focus, col: 2, row: 2, size: .w1h1),
            ControlCenterItem(kind: .timer, col: 3, row: 2, size: .w1h1),
            ControlCenterItem(kind: .spaces, col: 2, row: 3, size: .w1h1),
            ControlCenterItem(kind: .clipboard, col: 3, row: 3, size: .w1h1)
        ]

        var extraActions: [ControlModuleKind] = []
        if let storedCenter, let action = QuickActionType(rawValue: storedCenter),
           let kind = ControlModuleKind(quickAction: action) {
            extraActions.append(kind)
        }
        if let storedRadial {
            for raw in storedRadial {
                if let action = QuickActionType(rawValue: raw),
                   let kind = ControlModuleKind(quickAction: action) {
                    extraActions.append(kind)
                }
            }
        }

        let alreadyPlaced = Set(migrated.map { $0.kind })
        for kind in extraActions where !alreadyPlaced.contains(kind) && !migrated.contains(where: { $0.kind == kind }) {
            let slot = ControlGridLayoutEngine.firstAvailableSlot(for: .w1h1, in: migrated, startingAtRow: 4)
            migrated.append(ControlCenterItem(kind: kind, col: slot.col, row: slot.row, size: .w1h1))
        }

        // Ensure at least row 4 defaults appear if user had only standard items
        for item in Self.defaultItems where item.row >= 4 && !migrated.contains(where: { $0.kind == item.kind }) {
            let slot = ControlGridLayoutEngine.firstAvailableSlot(for: .w1h1, in: migrated, startingAtRow: 4)
            migrated.append(ControlCenterItem(kind: item.kind, col: slot.col, row: slot.row, size: .w1h1))
        }

        return migrated
    }

    func saveLayout() {
        if let encoded = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(encoded, forKey: layoutStorageKey)
        }
    }

    // MARK: - Grid Operations

    var occupiedColumnCount: Int {
        let baseCols = ControlGridLayoutEngine.occupiedColumnCount(in: items)
        return isEditMode ? min(ControlGridLayoutEngine.maximumColumnCount, baseCols + 1) : baseCols
    }

    var baseEditRowCount: Int {
        let baseRows = ControlGridLayoutEngine.occupiedRowCount(in: items)
        return isEditMode ? (baseRows + 1) : baseRows
    }

    var occupiedRowCount: Int {
        max(baseEditRowCount, previewMinimumRowCount)
    }

    func moveItem(
        id: UUID,
        toCol col: Int,
        toRow row: Int,
        maxColumns: Int = ControlGridLayoutEngine.maximumColumnCount
    ) {
        previewMinimumRowCount = 0
        let next = ControlGridLayoutEngine.moveItem(
            id: id,
            toCol: col,
            toRow: row,
            maxColumns: maxColumns,
            in: items
        )
        guard next != items else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            items = next
        }
        saveLayout()
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func resizeItem(
        id: UUID,
        to size: ControlGridSize,
        maxColumns: Int = ControlGridLayoutEngine.maximumColumnCount
    ) {
        previewMinimumRowCount = 0
        var next = ControlGridLayoutEngine.resizeItem(
            id: id,
            to: size,
            maxColumns: maxColumns,
            in: items
        )
        if let idx = next.firstIndex(where: { $0.id == id && $0.kind == .connectivityCluster }),
           let custom = next[idx].connectivityItems {
            let normalized = ConnectivityControlKind.normalized(custom, for: size)
            next[idx].connectivityItems = (normalized == ConnectivityControlKind.defaultItems(for: size)) ? nil : normalized
        }
        guard next != items else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            items = next
        }
        saveLayout()
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    }

    func addItem(
        kind: ControlModuleKind,
        size: ControlGridSize? = nil,
        connectivityItems: [ConnectivityControlKind]? = nil,
        pinnedShortcuts: [String]? = nil
    ) {
        let result = ControlGridLayoutEngine.addItem(
            kind: kind,
            size: size,
            connectivityItems: connectivityItems,
            pinnedShortcuts: pinnedShortcuts,
            in: items
        )
        withAnimation(.spring(response: 0.36, dampingFraction: 0.76)) {
            items = result.items
            selectedItemID = result.added.id
        }
        saveLayout()
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func updatePinnedShortcuts(id: UUID, shortcuts: [String]?) {
        guard let idx = items.firstIndex(where: { $0.id == id && $0.kind == .shortcuts }) else { return }
        var seen = Set<String>()
        let cleaned = (shortcuts ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        let stored: [String]? = cleaned.isEmpty ? nil : cleaned
        guard items[idx].pinnedShortcuts != stored else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
            items[idx].pinnedShortcuts = stored
        }
        saveLayout()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func updateConnectivityItems(id: UUID, items nextControls: [ConnectivityControlKind]) {
        guard let idx = items.firstIndex(where: { $0.id == id && $0.kind == .connectivityCluster }) else { return }
        let size = items[idx].gridSize
        let normalized = ConnectivityControlKind.normalized(nextControls, for: size)
        let stored: [ConnectivityControlKind]? = (normalized == ConnectivityControlKind.defaultItems(for: size))
            ? nil
            : normalized
        guard items[idx].connectivityItems != stored else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
            items[idx].connectivityItems = stored
        }
        saveLayout()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func removeItem(id: UUID) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
            items.removeAll { $0.id == id }
            if selectedItemID == id {
                selectedItemID = nil
            }
        }
        saveLayout()
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func resetToDefaults() {
        previewMinimumRowCount = 0
        withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
            items = Self.defaultItems
            useBlackIconBackgrounds = true
            selectedItemID = nil
        }
        saveLayout()
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    }

    func exitEditMode() {
        guard isEditMode || isCatalogPresented || isDraggingOrResizing else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
            isCatalogPresented = false
            isEditMode = false
            selectedItemID = nil
            isDraggingOrResizing = false
            previewMinimumRowCount = 0
        }
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func toggleBlackIconBackgrounds() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
            useBlackIconBackgrounds.toggle()
        }
    }

    // MARK: - Module Action Execution

    func execute(kind: ControlModuleKind, viewModel: NotchViewModel) {
        if let action = kind.quickActionType {
            switch action {
            case .mute:
                // Toggle audio mute directly in-place without closing Control Center
                viewModel.markControlCenterSliderInteraction(module: .volumeSlider)
                viewModel.volumeObserver.toggleMute()
                viewModel.endControlCenterSliderInteraction(delay: 0.35)
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                return

            case .focus:
                // Toggle Focus inside Control Center; if user wants full focus alert, FocusObserver emits if enabled
                toggleFocusInPlace(viewModel: viewModel)
                return

            default:
                QuickActionManager.shared.execute(action: action, viewModel: viewModel)
                return
            }
        }

        switch kind {
        case .mediaPlayer:
            viewModel.mediaObserver.openActiveMediaApp()
        case .connectivityCluster:
            viewModel.openNetworkSettings()
        case .volumeSlider:
            viewModel.openAudioRoutePicker()
        case .brightnessSlider:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        case .keyboardBrightnessSlider:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        case .batteryStatus:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        case .keepAwake:
            KeepAwakeManager.shared.toggle()
        case .micMute:
            AudioDeviceManager.shared.toggleInputMute()
        case .appearance:
            AppearanceControlManager.shared.toggleDarkMode()
        case .downloads:
            if let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                NSWorkspace.shared.open(downloadsURL)
            }
        case .shortcuts:
            ShortcutsWidgetManager.shared.openShortcutsApp()
        default:
            break
        }
    }

    func toggleFocusInPlace(viewModel: NotchViewModel) {
        guard !isTogglingFocus else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        if !AXIsProcessTrusted() {
            let promptOptions = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(promptOptions)
            return
        }

        isTogglingFocus = true
        let previousState = viewModel.focusObserver.isFocusActive
        viewModel.beginControlInteraction()

        DispatchQueue.global(qos: .userInitiated).async {
            _ = FocusSystemToggleHelper.toggleDoNotDisturbSilently()

            Task { @MainActor [weak self, weak viewModel] in
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard let self else { return }
                self.isTogglingFocus = false
                viewModel?.endControlInteraction(delay: 0.35)
                viewModel?.focusObserver.refreshStateAfterToggle(
                    fallbackToggleFrom: previousState,
                    emitAlert: false
                )
            }
        }
    }

    func openBluetoothSettings() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    func openWifiSettings() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") {
            if !NSWorkspace.shared.open(url),
               let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.network") {
                NSWorkspace.shared.open(fallback)
            }
        }
    }

    func openVPNSettings() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        if let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") {
            if !NSWorkspace.shared.open(url),
               let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.network") {
                NSWorkspace.shared.open(fallback)
            }
        }
    }

    func executeConnectivityControl(_ control: ConnectivityControlKind, viewModel: NotchViewModel) {
        switch control {
        case .wifi:
            openWifiSettings()
        case .hotspot:
            if viewModel.showHotspotBattery {
                viewModel.toggleHotspotManager()
            } else {
                viewModel.openNetworkSettings()
            }
        case .bluetooth:
            openBluetoothSettings()
        case .focus:
            toggleFocusInPlace(viewModel: viewModel)
        case .vpn:
            openVPNSettings()
        default:
            if let moduleKind = control.correspondingModuleKind {
                execute(kind: moduleKind, viewModel: viewModel)
            }
        }
    }
}

// MARK: - Native Silent Do Not Disturb Toggle Helper

private enum FocusSystemToggleHelper {

    private typealias IsSymbolicHotKeyEnabledFn = @convention(c) (Int32) -> Bool
    private typealias SetSymbolicHotKeyEnabledFn = @convention(c) (Int32, Bool) -> Int32
    private typealias GetSymbolicHotKeyValueFn = @convention(c) (
        Int32,
        UnsafeMutablePointer<UInt16>,
        UnsafeMutablePointer<UInt16>,
        UnsafeMutablePointer<UInt64>
    ) -> Int32
    private typealias SetSymbolicHotKeyValueFn = @convention(c) (Int32, UInt16, UInt16, UInt64) -> Int32

    private static let dndSymbolicHotKeyID: Int32 = 175 // 0xAF: Turn Do Not Disturb On/Off
    private static let tempKeyCode: UInt16 = 64        // kVK_F17
    private static let tempModifiers: UInt64 = CGEventFlags([
        .maskCommand, .maskAlternate, .maskControl, .maskShift
    ]).rawValue // 0x1E0000

    /// Triggers macOS NotificationCenter's built-in Do Not Disturb symbolic hotkey (`175`)
    /// silently in the background without opening Control Center or clicking any UI elements.
    static func toggleDoNotDisturbSilently() -> Bool {
        guard let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2),
              let isEnabledPtr = dlsym(rtldDefault, "CGSIsSymbolicHotKeyEnabled"),
              let setEnabledPtr = dlsym(rtldDefault, "CGSSetSymbolicHotKeyEnabled"),
              let getValuePtr = dlsym(rtldDefault, "CGSGetSymbolicHotKeyValue"),
              let setValuePtr = dlsym(rtldDefault, "CGSSetSymbolicHotKeyValue") else {
            return false
        }

        let isEnabled = unsafeBitCast(isEnabledPtr, to: IsSymbolicHotKeyEnabledFn.self)
        let setEnabled = unsafeBitCast(setEnabledPtr, to: SetSymbolicHotKeyEnabledFn.self)
        let getValue = unsafeBitCast(getValuePtr, to: GetSymbolicHotKeyValueFn.self)
        let setValue = unsafeBitCast(setValuePtr, to: SetSymbolicHotKeyValueFn.self)

        var origUnichar: UInt16 = 0
        var origKeyCode: UInt16 = 0
        var origModifiers: UInt64 = 0
        let wasEnabled = isEnabled(dndSymbolicHotKeyID)
        let getErr = getValue(dndSymbolicHotKeyID, &origUnichar, &origKeyCode, &origModifiers)
        guard getErr == 0 else { return false }

        defer {
            _ = setValue(dndSymbolicHotKeyID, origUnichar, origKeyCode, origModifiers)
            _ = setEnabled(dndSymbolicHotKeyID, wasEnabled)
        }

        guard setValue(dndSymbolicHotKeyID, 0xFFFF, tempKeyCode, tempModifiers) == 0,
              setEnabled(dndSymbolicHotKeyID, true) == 0 else {
            return false
        }

        Thread.sleep(forTimeInterval: 0.015)

        let source = CGEventSource(stateID: .hidSystemState)
        let flags = CGEventFlags(rawValue: tempModifiers)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(tempKeyCode), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(tempKeyCode), keyDown: false) else {
            return false
        }

        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        Thread.sleep(forTimeInterval: 0.045)
        return true
    }
}

// MARK: - Keep Awake (IOPMAssertion Caffeinate) Manager

@MainActor
final class KeepAwakeManager: ObservableObject {

    static let shared = KeepAwakeManager()

    @Published private(set) var isActive: Bool = false
    @Published private(set) var expiresAt: Date? = nil
    @Published private(set) var selectedDurationMinutes: Int? = nil

    private nonisolated(unsafe) var assertionID: IOPMAssertionID = 0
    private nonisolated(unsafe) var hasAssertion: Bool = false
    private var expirationWorkItem: DispatchWorkItem?

    private init() {}

    deinit {
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
        }
    }

    func toggle() {
        if isActive {
            deactivate()
        } else {
            activate(durationMinutes: selectedDurationMinutes)
        }
    }

    func selectDuration(_ minutes: Int?) {
        if isActive && selectedDurationMinutes == minutes {
            deactivate()
        } else {
            activate(durationMinutes: minutes)
        }
    }

    func activate(durationMinutes: Int?) {
        expirationWorkItem?.cancel()
        expirationWorkItem = nil

        if !hasAssertion {
            var newID: IOPMAssertionID = 0
            let reason = "DynamicNotch Keep Awake" as CFString
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &newID
            )
            guard result == kIOReturnSuccess else { return }
            assertionID = newID
            hasAssertion = true
        }

        isActive = true
        selectedDurationMinutes = durationMinutes

        if let minutes = durationMinutes, minutes > 0 {
            let interval = TimeInterval(minutes * 60)
            expiresAt = Date().addingTimeInterval(interval)
            let workItem = DispatchWorkItem { [weak self] in
                self?.deactivate()
            }
            expirationWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: workItem)
        } else {
            expiresAt = nil
        }

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func deactivate() {
        expirationWorkItem?.cancel()
        expirationWorkItem = nil

        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            hasAssertion = false
        }

        isActive = false
        expiresAt = nil
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func statusSubtitle(at now: Date = Date()) -> String {
        guard isActive else { return "Kapalı" }
        guard let expiresAt else { return "Süresiz Açık" }

        let remainingMinutes = max(1, Int(ceil(expiresAt.timeIntervalSince(now) / 60.0)))
        if remainingMinutes >= 60 {
            let h = remainingMinutes / 60
            let m = remainingMinutes % 60
            return m == 0 ? "\(h) sa kaldı" : "\(h)s \(m)d"
        }
        return "\(remainingMinutes) dk kaldı"
    }
}

// MARK: - Appearance (Dark Mode & Night Shift) Manager

@MainActor
final class AppearanceControlManager: ObservableObject {

    static let shared = AppearanceControlManager()

    @Published private(set) var isDarkMode: Bool = false
    @Published private(set) var isNightShiftEnabled: Bool = false
    @Published private(set) var isNightShiftAvailable: Bool = false

    private struct CBBlueLightStatusData {
        var active: ObjCBool = false
        var enabled: ObjCBool = false
        var sunSchedulePermitted: ObjCBool = false
        var mode: Int32 = 0
        var schedule: (Int32, Int32, Int32, Int32) = (0, 0, 0, 0)
        var disableFlags: UInt64 = 0
        var available: ObjCBool = false
    }

    private var blueLightClient: NSObject?
    private var blueLightClass: AnyClass?
    private nonisolated(unsafe) var themeObserverToken: NSObjectProtocol?

    private init() {
        setupBlueLightClientIfNeeded()
        refreshState()

        themeObserverToken = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDarkModeStatus()
            }
        }
    }

    deinit {
        if let token = themeObserverToken {
            DistributedNotificationCenter.default().removeObserver(token)
        }
    }

    func refreshState() {
        refreshDarkModeStatus()
        refreshNightShiftStatus()
    }

    func refreshDarkModeStatus() {
        let dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        if isDarkMode != dark {
            isDarkMode = dark
        }
    }

    func toggleDarkMode() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let source = "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
            if let script = NSAppleScript(source: source) {
                var error: NSDictionary?
                script.executeAndReturnError(&error)
            }
            Task { @MainActor [weak self] in
                self?.refreshDarkModeStatus()
                try? await Task.sleep(nanoseconds: 160_000_000)
                self?.refreshDarkModeStatus()
            }
        }
    }

    func refreshNightShiftStatus() {
        setupBlueLightClientIfNeeded()
        guard let client = blueLightClient, let cls = blueLightClass else { return }

        let getSelector = NSSelectorFromString("getBlueLightStatus:")
        guard let method = class_getInstanceMethod(cls, getSelector) else { return }

        typealias GetBlueLightStatusFn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> ObjCBool
        let impl = unsafeBitCast(method_getImplementation(method), to: GetBlueLightStatusFn.self)

        var data = CBBlueLightStatusData()
        let ok = withUnsafeMutablePointer(to: &data) { ptr in
            impl(client, getSelector, UnsafeMutableRawPointer(ptr)).boolValue
        }
        if ok {
            isNightShiftEnabled = data.enabled.boolValue
            isNightShiftAvailable = data.available.boolValue
        }
    }

    func toggleNightShift() {
        setupBlueLightClientIfNeeded()
        guard let client = blueLightClient, let cls = blueLightClass else { return }

        let target = !isNightShiftEnabled
        let setSelector = NSSelectorFromString("setEnabled:")
        guard let method = class_getInstanceMethod(cls, setSelector) else { return }

        typealias SetBlueLightEnabledFn = @convention(c) (AnyObject, Selector, ObjCBool) -> ObjCBool
        let impl = unsafeBitCast(method_getImplementation(method), to: SetBlueLightEnabledFn.self)

        if impl(client, setSelector, ObjCBool(target)).boolValue {
            isNightShiftEnabled = target
        }
        refreshNightShiftStatus()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    private func setupBlueLightClientIfNeeded() {
        guard blueLightClient == nil else { return }
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        guard let cls = NSClassFromString("CBBlueLightClient") else { return }
        blueLightClass = cls

        let supportsSelector = NSSelectorFromString("supportsBlueLightReduction")
        if let method = class_getClassMethod(cls, supportsSelector) {
            typealias SupportsFn = @convention(c) (AnyClass, Selector) -> ObjCBool
            let impl = unsafeBitCast(method_getImplementation(method), to: SupportsFn.self)
            isNightShiftAvailable = impl(cls, supportsSelector).boolValue
        }

        if let nsObjType = cls as? NSObject.Type {
            blueLightClient = nsObjType.init()
        }
    }
}

// MARK: - Shortcuts Lazy Launcher Manager

@MainActor
final class ShortcutsWidgetManager: ObservableObject {

    struct ShortcutEntry: Identifiable, Equatable, Hashable {
        let id: String
        let name: String
    }

    private final class PipeDataBox: @unchecked Sendable {
        var data = Data()
    }

    static let shared = ShortcutsWidgetManager()

    @Published private(set) var entries: [ShortcutEntry] = []
    @Published private(set) var shortcutNames: [String] = []
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var runningShortcuts: Set<String> = []
    @Published private(set) var lastCompletedShortcut: String? = nil

    private var identifierByName: [String: String] = [:]
    private var activeProcesses: [UUID: Process] = [:]
    private var activeExecutionItems: [ShortcutExecutionItem] = []
    private var cancelledExecutionIDs: Set<UUID> = []
    private var hasLoadedOnce: Bool = false
    private var completionClearWorkItem: DispatchWorkItem?

    private init() {}

    func isRunning(_ name: String) -> Bool {
        runningShortcuts.contains(name)
    }

    var hasRunningShortcut: Bool {
        !runningShortcuts.isEmpty
    }

    func loadShortcutsIfNeeded(force: Bool = false) {
        if !force && (hasLoadedOnce || isLoading) { return }
        isLoading = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list", "--show-identifiers"]
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            let stdoutPipe = Pipe()
            process.standardOutput = stdoutPipe

            var parsedEntries: [ShortcutEntry] = []
            var parsedNames: [String] = []
            var parsedIdentifiers: [String: String] = [:]

            do {
                try process.run()
                let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()

                if process.terminationStatus == 0,
                   let output = String(data: data, encoding: .utf8) {
                    var seenNames = Set<String>()
                    for rawLine in output.components(separatedBy: .newlines) {
                        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !line.isEmpty else { continue }
                        let entry = Self.parseShortcutLine(line)
                        guard seenNames.insert(entry.name).inserted else { continue }
                        parsedEntries.append(entry)
                        parsedNames.append(entry.name)
                        if entry.id != entry.name {
                            parsedIdentifiers[entry.name] = entry.id
                        }
                    }
                }
            } catch {
                parsedEntries = []
                parsedNames = []
                parsedIdentifiers = [:]
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.entries = parsedEntries
                self.shortcutNames = parsedNames
                self.identifierByName = parsedIdentifiers
                self.hasLoadedOnce = true
                self.isLoading = false
            }
        }
    }

    func runShortcut(_ name: String) {
        guard !runningShortcuts.contains(name) else { return }
        runningShortcuts.insert(name)
        if lastCompletedShortcut == name {
            completionClearWorkItem?.cancel()
            lastCompletedShortcut = nil
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

        let startedAt = Date()
        let executionID = UUID()
        let executionItem = ShortcutExecutionItem(
            id: executionID,
            name: name,
            startedAt: startedAt,
            phase: .running
        )
        activeExecutionItems.append(executionItem)
        NotchViewModel.shared?.presentShortcutExecution(executionItem)

        let targetArg = identifierByName[name] ?? name
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", targetArg]
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        activeProcesses[executionID] = process

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var succeeded = false
            var capturedOutput: String? = nil
            let stdoutBox = PipeDataBox()

            do {
                try process.run()
                let ioGroup = DispatchGroup()
                ioGroup.enter()
                DispatchQueue.global(qos: .utility).async {
                    stdoutBox.data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    ioGroup.leave()
                }
                _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                ioGroup.wait()
                process.waitUntilExit()
                succeeded = (process.terminationStatus == 0)

                if succeeded && !stdoutBox.data.isEmpty {
                    let sliced = stdoutBox.data.prefix(4096)
                    let raw = String(decoding: sliced, as: UTF8.self)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !raw.isEmpty {
                        capturedOutput = raw
                    }
                }
            } catch {
                succeeded = false
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeProcesses.removeValue(forKey: executionID)

                if self.cancelledExecutionIDs.remove(executionID) != nil {
                    self.activeExecutionItems.removeAll { $0.id == executionID }
                    self.runningShortcuts.remove(name)
                    NotchViewModel.shared?.endShortcutExecution(nextRunning: self.activeExecutionItems.last)
                    return
                }

                let elapsed = Date().timeIntervalSince(startedAt)
                if elapsed < 0.35 {
                    let delayNs = UInt64((0.35 - elapsed) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: delayNs)
                }

                if self.cancelledExecutionIDs.remove(executionID) != nil {
                    self.activeExecutionItems.removeAll { $0.id == executionID }
                    self.runningShortcuts.remove(name)
                    NotchViewModel.shared?.endShortcutExecution(nextRunning: self.activeExecutionItems.last)
                    return
                }

                self.activeExecutionItems.removeAll { $0.id == executionID }
                self.runningShortcuts.remove(name)

                let fallbackOpened = !succeeded ? self.openShortcutViaURLScheme(name: name) : false
                let finalSuccess = succeeded || fallbackOpened

                if finalSuccess {
                    self.completionClearWorkItem?.cancel()
                    self.lastCompletedShortcut = name
                    let clearItem = DispatchWorkItem { [weak self] in
                        if self?.lastCompletedShortcut == name {
                            self?.lastCompletedShortcut = nil
                        }
                    }
                    self.completionClearWorkItem = clearItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: clearItem)
                }

                let completedItem = ShortcutExecutionItem(
                    id: executionID,
                    name: name,
                    startedAt: startedAt,
                    phase: finalSuccess ? .completed : .failed,
                    outputText: succeeded ? capturedOutput : nil,
                    usedURLSchemeFallback: fallbackOpened
                )
                NotchViewModel.shared?.completeShortcutExecution(
                    completedItem,
                    nextRunning: self.activeExecutionItems.last
                )
            }
        }
    }

    func cancelShortcut(id: UUID) {
        cancelledExecutionIDs.insert(id)
        if let process = activeProcesses.removeValue(forKey: id), process.isRunning {
            process.terminate()
        }
        let cancelledName = activeExecutionItems.first(where: { $0.id == id })?.name
        activeExecutionItems.removeAll { $0.id == id }
        if let cancelledName {
            runningShortcuts.remove(cancelledName)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        NotchViewModel.shared?.endShortcutExecution(nextRunning: activeExecutionItems.last)
    }

    @discardableResult
    func openShortcutViaURLScheme(name: String) -> Bool {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = name.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: "shortcuts://run-shortcut?name=\(encoded)") else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    func openShortcutsApp() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: nil)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app"))
        }
    }

    nonisolated private static func parseShortcutLine(_ line: String) -> ShortcutEntry {
        guard line.hasSuffix(")"),
              let openRange = line.range(of: " (", options: .backwards) else {
            return ShortcutEntry(id: line, name: line)
        }
        let closeIdx = line.index(before: line.endIndex)
        guard openRange.upperBound < closeIdx else {
            return ShortcutEntry(id: line, name: line)
        }
        let uuidCandidate = String(line[openRange.upperBound..<closeIdx])
        guard UUID(uuidString: uuidCandidate) != nil else {
            return ShortcutEntry(id: line, name: line)
        }
        let parsedName = String(line[..<openRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !parsedName.isEmpty else {
            return ShortcutEntry(id: line, name: line)
        }
        return ShortcutEntry(id: uuidCandidate, name: parsedName)
    }
}
