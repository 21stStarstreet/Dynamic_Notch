// ShortcutsWidgetManager.swift
// DynamicNotch / Features / ControlCenter
//
// Shortcuts Lazy Launcher Manager.

import SwiftUI
import AppKit
import Combine

@MainActor
final class ShortcutsWidgetManager: ObservableObject {

    struct ShortcutEntry: Identifiable, Equatable, Hashable {
        let id: String
        let name: String
    }

    private final class ProcessExecutionGate: @unchecked Sendable {
        private let lock = NSLock()
        private var isCancelled = false
        private weak var process: Process?

        var wasCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return isCancelled
        }

        func attachAndCheckShouldRun(_ process: Process) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !isCancelled else { return false }
            self.process = process
            return true
        }

        func cancel() {
            lock.lock()
            isCancelled = true
            let runningProcess = process
            lock.unlock()
            if let runningProcess, runningProcess.isRunning {
                runningProcess.terminate()
            }
        }
    }

    static let shared = ShortcutsWidgetManager()
    private(set) static var hasInitialized: Bool = false

    @Published private(set) var shortcutNames: [String] = []
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var runningShortcuts: Set<String> = []
    @Published private(set) var lastCompletedShortcut: String? = nil

    private var identifierByName: [String: String] = [:]
    private var activeGates: [UUID: ProcessExecutionGate] = [:]
    private var activeLoadGate: ProcessExecutionGate?
    private var runningExecutionIDsByName: [String: Set<UUID>] = [:]
    private var activeExecutionItems: [ShortcutExecutionItem] = []
    private var cancelledExecutionIDs: Set<UUID> = []
    private var hasLoadedOnce: Bool = false
    private var loadGeneration: UInt64 = 0
    private var completionClearWorkItem: DispatchWorkItem?

    private init() {
        Self.hasInitialized = true
    }

    func isRunning(_ name: String) -> Bool {
        runningShortcuts.contains(name)
    }

    var hasRunningShortcut: Bool {
        !runningShortcuts.isEmpty
    }

    private func syncRunningShortcuts() {
        let updated = Set(runningExecutionIDsByName.keys)
        if runningShortcuts != updated {
            runningShortcuts = updated
        }
    }

    private func unregisterExecution(id: UUID, name: String) {
        guard var ids = runningExecutionIDsByName[name] else { return }
        ids.remove(id)
        if ids.isEmpty {
            runningExecutionIDsByName.removeValue(forKey: name)
        } else {
            runningExecutionIDsByName[name] = ids
        }
        syncRunningShortcuts()
    }

    func loadShortcutsIfNeeded(force: Bool = false) {
        if !force && (hasLoadedOnce || isLoading) { return }
        isLoading = true
        loadGeneration &+= 1
        let generation = loadGeneration
        activeLoadGate?.cancel()
        let loadGate = ProcessExecutionGate()
        activeLoadGate = loadGate

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list", "--show-identifiers"]
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            let stdoutPipe = Pipe()
            process.standardOutput = stdoutPipe

            var parsedNames: [String] = []
            var parsedIdentifiers: [String: String] = [:]

            if loadGate.attachAndCheckShouldRun(process) {
                do {
                    try process.run()
                    if loadGate.wasCancelled && process.isRunning {
                        process.terminate()
                    }
                    let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()

                    if !loadGate.wasCancelled,
                       process.terminationStatus == 0,
                       let output = String(data: data, encoding: .utf8) {
                        var seenNames = Set<String>()
                        for rawLine in output.components(separatedBy: .newlines) {
                            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !line.isEmpty else { continue }
                            let entry = Self.parseShortcutLine(line)
                            guard seenNames.insert(entry.name).inserted else { continue }
                            parsedNames.append(entry.name)
                            if entry.id != entry.name {
                                parsedIdentifiers[entry.name] = entry.id
                            }
                        }
                    }
                } catch {
                    parsedNames = []
                    parsedIdentifiers = [:]
                }
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.activeLoadGate === loadGate {
                    self.activeLoadGate = nil
                }
                guard self.loadGeneration == generation, !loadGate.wasCancelled else { return }
                self.shortcutNames = parsedNames
                self.identifierByName = parsedIdentifiers
                self.hasLoadedOnce = true
                self.isLoading = false
            }
        }
    }

    func runShortcut(_ name: String) {
        guard !runningShortcuts.contains(name) else { return }

        let startedAt = Date()
        let executionID = UUID()
        runningExecutionIDsByName[name, default: []].insert(executionID)
        syncRunningShortcuts()

        if lastCompletedShortcut == name {
            completionClearWorkItem?.cancel()
            lastCompletedShortcut = nil
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)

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
        process.standardError = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe

        let gate = ProcessExecutionGate()
        activeGates[executionID] = gate

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var succeeded = false
            var capturedOutput: String? = nil
            let maxCapturedBytes = 65_536
            var capturedData = Data()
            var timeoutWorkItem: DispatchWorkItem?

            if gate.attachAndCheckShouldRun(process) {
                do {
                    try process.run()

                    let timeoutItem = DispatchWorkItem {
                        if process.isRunning {
                            process.terminate()
                        }
                    }
                    timeoutWorkItem = timeoutItem
                    DispatchQueue.global(qos: .utility).asyncAfter(
                        deadline: .now() + 120.0,
                        execute: timeoutItem
                    )

                    if gate.wasCancelled && process.isRunning {
                        process.terminate()
                    }

                    let readHandle = stdoutPipe.fileHandleForReading
                    while true {
                        let chunk = readHandle.availableData
                        if chunk.isEmpty { break }
                        if capturedData.count < maxCapturedBytes {
                            let remaining = maxCapturedBytes - capturedData.count
                            capturedData.append(chunk.prefix(remaining))
                        }
                    }

                    process.waitUntilExit()
                    timeoutItem.cancel()
                    succeeded = !gate.wasCancelled && (process.terminationStatus == 0)

                    if succeeded && !capturedData.isEmpty {
                        let sliced = capturedData.prefix(4096)
                        let raw = String(decoding: sliced, as: UTF8.self)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !raw.isEmpty {
                            capturedOutput = raw
                        }
                    }
                } catch {
                    timeoutWorkItem?.cancel()
                    succeeded = false
                }
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeGates.removeValue(forKey: executionID)

                let wasCancelledImmediately = gate.wasCancelled || (self.cancelledExecutionIDs.remove(executionID) != nil)
                if wasCancelledImmediately {
                    self.activeExecutionItems.removeAll { $0.id == executionID }
                    self.unregisterExecution(id: executionID, name: name)
                    NotchViewModel.shared?.endShortcutExecution(nextRunning: self.activeExecutionItems.last)
                    return
                }

                let elapsed = Date().timeIntervalSince(startedAt)
                if elapsed < 0.35 {
                    let delayNs = UInt64((0.35 - elapsed) * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: delayNs)
                }

                let wasCancelledDuringGrace = gate.wasCancelled || (self.cancelledExecutionIDs.remove(executionID) != nil)
                if wasCancelledDuringGrace {
                    self.activeExecutionItems.removeAll { $0.id == executionID }
                    self.unregisterExecution(id: executionID, name: name)
                    NotchViewModel.shared?.endShortcutExecution(nextRunning: self.activeExecutionItems.last)
                    return
                }

                self.cancelledExecutionIDs.remove(executionID)
                self.activeExecutionItems.removeAll { $0.id == executionID }
                self.unregisterExecution(id: executionID, name: name)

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
        activeGates.removeValue(forKey: id)?.cancel()
        let cancelledName = activeExecutionItems.first(where: { $0.id == id })?.name
        activeExecutionItems.removeAll { $0.id == id }
        if let cancelledName {
            unregisterExecution(id: id, name: cancelledName)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        NotchViewModel.shared?.endShortcutExecution(nextRunning: activeExecutionItems.last)
    }

    func cancelAllActiveProcesses() {
        completionClearWorkItem?.cancel()
        completionClearWorkItem = nil
        loadGeneration &+= 1
        activeLoadGate?.cancel()
        activeLoadGate = nil
        isLoading = false

        let gates = Array(activeGates.values)
        activeGates.removeAll()
        for gate in gates {
            gate.cancel()
        }
        for item in activeExecutionItems {
            cancelledExecutionIDs.insert(item.id)
        }
        activeExecutionItems.removeAll()
        runningExecutionIDsByName.removeAll()
        syncRunningShortcuts()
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
