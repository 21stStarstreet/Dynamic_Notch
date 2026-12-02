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
import UniformTypeIdentifiers

struct ControlCenterLayoutPreset: Codable, Equatable {
    var schemaVersion: Int
    var exportedAt: Date
    var useBlackIconBackgrounds: Bool
    var items: [ControlCenterItem]
}

enum ControlCenterLayoutTransferError: LocalizedError {
    case invalidFormat
    case emptyLayout

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Geçerli bir DynamicNotch hızlı erişim düzeni bulunamadı."
        case .emptyLayout:
            return "İçe aktarılan düzen en az bir modül içermelidir."
        }
    }
}

@MainActor
final class ControlCenterManager: ObservableObject {

    static let shared = ControlCenterManager()

    // MARK: - Persistence Keys

    private let layoutStorageKey = "DynamicNotch_controlCenterLayout_v3_landscape"
    private let migrationDoneKey = "DynamicNotch_controlCenterMigrationDone_v3_landscape"
    private let blackIconBackgroundsKey = "DynamicNotch_controlCenterBlackIconBg_v1"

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
            guard oldValue != useBlackIconBackgrounds else { return }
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

    /// True while an AppKit context menu (`Boyut Değiştir`, etc.) is open inside Control Center.
    private(set) var isMenuTracking: Bool = false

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
                guard let self,
                      NotchViewModel.shared?.isExpanded == true,
                      NotchViewModel.shared?.displayedContent == .emptySquareMenu,
                      !self.isMenuTracking else { return }
                self.isMenuTracking = true
            }
        }

        let endToken = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isMenuTracking else { return }
                self.isMenuTracking = false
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
        if previewMinimumRowCount != 0 {
            previewMinimumRowCount = 0
        }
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
        if previewMinimumRowCount != 0 {
            previewMinimumRowCount = 0
        }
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
        if previewMinimumRowCount != 0 {
            previewMinimumRowCount = 0
        }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
            items = Self.defaultItems
            if !useBlackIconBackgrounds {
                useBlackIconBackgrounds = true
            }
            if selectedItemID != nil {
                selectedItemID = nil
            }
        }
        saveLayout()
        scheduleBoundsRefresh()
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    }

    func exitEditMode() {
        guard isEditMode || isCatalogPresented || isDraggingOrResizing else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
            if isCatalogPresented { isCatalogPresented = false }
            if isEditMode { isEditMode = false }
            if selectedItemID != nil { selectedItemID = nil }
            if isDraggingOrResizing { isDraggingOrResizing = false }
            if previewMinimumRowCount != 0 { previewMinimumRowCount = 0 }
        }
        scheduleBoundsRefresh()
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

        DispatchQueue.global(qos: .userInitiated).async { [weak self, weak viewModel] in
            let toggled = FocusSystemToggleHelper.toggleDoNotDisturbSilently()

            Task { @MainActor [weak self, weak viewModel] in
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard let self else { return }
                self.isTogglingFocus = false
                viewModel?.endControlInteraction(delay: 0.35)
                viewModel?.focusObserver.refreshStateAfterToggle(
                    fallbackToggleFrom: previousState,
                    didToggleSucceed: toggled,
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

    // MARK: - Layout Export & Import

    func exportLayoutJSONData() -> Data? {
        let preset = ControlCenterLayoutPreset(
            schemaVersion: 1,
            exportedAt: Date(),
            useBlackIconBackgrounds: useBlackIconBackgrounds,
            items: items
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(preset)
    }

    func importLayout(from data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decodedItems: [ControlCenterItem]
        let importedBlackBackgrounds: Bool?

        if let preset = try? decoder.decode(ControlCenterLayoutPreset.self, from: data) {
            decodedItems = preset.items
            importedBlackBackgrounds = preset.useBlackIconBackgrounds
        } else if let rawItems = try? decoder.decode([ControlCenterItem].self, from: data) {
            decodedItems = rawItems
            importedBlackBackgrounds = nil
        } else {
            throw ControlCenterLayoutTransferError.invalidFormat
        }

        guard !decodedItems.isEmpty else {
            throw ControlCenterLayoutTransferError.emptyLayout
        }

        var seenIDs = Set<UUID>()
        let sanitized: [ControlCenterItem] = decodedItems.map { item in
            let validSize = item.kind.supportedSizes.contains(item.gridSize)
                ? item.gridSize
                : item.kind.defaultSize
            let normalizedConnectivity: [ConnectivityControlKind]? = {
                guard item.kind == .connectivityCluster, let custom = item.connectivityItems else {
                    return nil
                }
                let normalized = ConnectivityControlKind.normalized(custom, for: validSize)
                return (normalized == ConnectivityControlKind.defaultItems(for: validSize)) ? nil : normalized
            }()
            let uniqueID = seenIDs.insert(item.id).inserted ? item.id : UUID()
            return ControlCenterItem(
                id: uniqueID,
                kind: item.kind,
                col: max(0, item.col),
                row: max(0, item.row),
                size: validSize,
                connectivityItems: normalizedConnectivity,
                pinnedShortcuts: item.pinnedShortcuts
            )
        }

        let normalized = ControlGridLayoutEngine.normalize(sanitized)
        guard !normalized.isEmpty else {
            throw ControlCenterLayoutTransferError.emptyLayout
        }

        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
            items = normalized
            if let importedBlackBackgrounds {
                useBlackIconBackgrounds = importedBlackBackgrounds
            }
            selectedItemID = nil
            previewMinimumRowCount = 0
        }
        saveLayout()
        NotchViewModel.shared?.refreshSquareMenuBounds(animated: true)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    }

    func exportLayoutToFile() {
        guard let data = exportLayoutJSONData() else { return }
        NotchViewModel.shared?.beginControlInteraction()
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSSavePanel()
        panel.title = "Hızlı Erişim Düzenini Dışa Aktar"
        panel.message = "Mevcut hızlı erişim ızgara düzenini paylaşmak veya testlerde kullanmak için kaydedin."
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "DynamicNotch-Duzen.json"
        panel.canCreateDirectories = true

        let response = panel.runModal()
        if response == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            } catch {
                presentTransferError(error)
            }
        }
        NotchViewModel.shared?.endControlInteraction(delay: 0.35)
    }

    func importLayoutFromFile() {
        NotchViewModel.shared?.beginControlInteraction()
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSOpenPanel()
        panel.title = "Hızlı Erişim Düzenini İçe Aktar"
        panel.message = "Daha önce dışa aktarılmış bir DynamicNotch düzen dosyasını (.json) seçin."
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        let response = panel.runModal()
        if response == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try importLayout(from: data)
            } catch {
                presentTransferError(error)
            }
        }
        NotchViewModel.shared?.endControlInteraction(delay: 0.35)
    }

    func copyLayoutToClipboard() {
        guard let data = exportLayoutJSONData(),
              let jsonString = String(data: data, encoding: .utf8) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(jsonString, forType: .string)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func importLayoutFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string),
              let data = text.data(using: .utf8) else {
            NSSound.beep()
            presentTransferError(ControlCenterLayoutTransferError.invalidFormat)
            return
        }
        do {
            try importLayout(from: data)
        } catch {
            NSSound.beep()
            presentTransferError(error)
        }
    }

    private func presentTransferError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Düzen Aktarılamadı"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "Tamam")
        alert.runModal()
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
