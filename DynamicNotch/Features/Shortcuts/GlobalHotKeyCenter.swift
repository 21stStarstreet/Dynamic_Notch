// GlobalHotKeyCenter.swift
// DynamicNotch / Features / Shortcuts
//
// Centralized Carbon global hotkey dispatcher for the entire app.
// Installs a single `InstallEventHandler(GetApplicationEventTarget(), ...)` and routes
// registered key combinations via unique numeric IDs in O(1) dictionary lookup.

import AppKit
import Carbon

struct GlobalHotKeyToken: Hashable, Sendable {
    let id: UInt32
}

struct GlobalHotKeyBinding {
    let keyCode: UInt32
    let modifiers: UInt32
    let handler: @MainActor () -> Void
}

enum DynamicNotchShortcut: CaseIterable {
    case timer
    case hideNotch
    case externalDrive
    case calendar
    case hotspot
    case quickNote
    case quickReminder
    case scribble

    var keyCode: UInt32 {
        switch self {
        case .timer:         return UInt32(kVK_ANSI_T)
        case .hideNotch:     return UInt32(kVK_ANSI_H)
        case .externalDrive: return UInt32(kVK_ANSI_E)
        case .calendar:      return UInt32(kVK_ANSI_C)
        case .hotspot:       return UInt32(kVK_ANSI_P)
        case .quickNote:     return UInt32(kVK_ANSI_N)
        case .quickReminder: return UInt32(kVK_ANSI_R)
        case .scribble:      return UInt32(kVK_ANSI_W)
        }
    }

    var modifiers: UInt32 {
        UInt32(optionKey | shiftKey)
    }

    var notificationKey: String {
        switch self {
        case .timer:         return "T"
        case .hideNotch:     return "H"
        case .externalDrive: return "E"
        case .calendar:      return "C"
        case .hotspot:       return "P"
        case .quickNote:     return "N"
        case .quickReminder: return "R"
        case .scribble:      return "W"
        }
    }

    var notificationAction: String {
        switch self {
        case .timer:         return "timer"
        case .hideNotch:     return "hideNotch"
        case .externalDrive: return "externalDrive"
        case .calendar:      return "calendar"
        case .hotspot:       return "hotspot"
        case .quickNote:     return "quickNote"
        case .quickReminder: return "quickReminder"
        case .scribble:      return "scribble"
        }
    }
}

@MainActor
final class GlobalHotKeyCenter {

    static let shared = GlobalHotKeyCenter()

    // Signature 'DNHC' (0x444E4843)
    nonisolated private static let signature = OSType(0x444E4843)

    private var eventHandlerRef: EventHandlerRef?
    private var nextID: UInt32 = 1
    private var registrations: [UInt32: (ref: EventHotKeyRef, handler: @MainActor () -> Void)] = [:]

    private init() {}

    @discardableResult
    func register(
        keyCode: UInt32,
        modifiers: UInt32,
        handler: @escaping @MainActor () -> Void
    ) -> GlobalHotKeyToken? {
        guard ensureEventHandlerInstalled() else { return nil }

        let id = allocateNextID()
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        var hotKeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        guard status == noErr, let ref = hotKeyRef else {
            if registrations.isEmpty {
                removeEventHandlerIfNeeded()
            }
            return nil
        }

        registrations[id] = (ref: ref, handler: handler)
        return GlobalHotKeyToken(id: id)
    }

    @discardableResult
    func registerGroup(_ bindings: [GlobalHotKeyBinding]) -> [GlobalHotKeyToken] {
        bindings.compactMap { binding in
            register(keyCode: binding.keyCode, modifiers: binding.modifiers, handler: binding.handler)
        }
    }

    @discardableResult
    func registerKeyboardBrightnessShortcuts(
        onStepUp: @escaping @MainActor (Bool) -> Void,
        onStepDown: @escaping @MainActor (Bool) -> Void
    ) -> [GlobalHotKeyToken] {
        let kVK_F5: UInt32 = 0x60        // 96
        let kVK_F6: UInt32 = 0x61        // 97
        let kVK_DownArrow: UInt32 = 0x7D // 125
        let kVK_UpArrow: UInt32 = 0x7E   // 126

        let optMod = UInt32(optionKey)
        let optShiftMod = UInt32(optionKey | shiftKey)
        let ctrlOptMod = UInt32(controlKey | optionKey)
        let ctrlOptShiftMod = UInt32(controlKey | optionKey | shiftKey)

        return registerGroup([
            GlobalHotKeyBinding(keyCode: kVK_F5, modifiers: optMod) { onStepDown(false) },
            GlobalHotKeyBinding(keyCode: kVK_F6, modifiers: optMod) { onStepUp(false) },
            GlobalHotKeyBinding(keyCode: kVK_F5, modifiers: optShiftMod) { onStepDown(true) },
            GlobalHotKeyBinding(keyCode: kVK_F6, modifiers: optShiftMod) { onStepUp(true) },
            GlobalHotKeyBinding(keyCode: kVK_DownArrow, modifiers: ctrlOptMod) { onStepDown(false) },
            GlobalHotKeyBinding(keyCode: kVK_UpArrow, modifiers: ctrlOptMod) { onStepUp(false) },
            GlobalHotKeyBinding(keyCode: kVK_DownArrow, modifiers: ctrlOptShiftMod) { onStepDown(true) },
            GlobalHotKeyBinding(keyCode: kVK_UpArrow, modifiers: ctrlOptShiftMod) { onStepUp(true) }
        ])
    }

    func unregister(_ token: GlobalHotKeyToken) {
        guard let entry = registrations.removeValue(forKey: token.id) else { return }
        UnregisterEventHotKey(entry.ref)
        if registrations.isEmpty {
            removeEventHandlerIfNeeded()
        }
    }

    func unregister(_ tokens: [GlobalHotKeyToken]) {
        for token in tokens {
            unregister(token)
        }
    }

    func unregisterAll() {
        for entry in registrations.values {
            UnregisterEventHotKey(entry.ref)
        }
        registrations.removeAll()
        removeEventHandlerIfNeeded()
    }

    private func allocateNextID() -> UInt32 {
        var candidate = nextID == 0 ? 1 : nextID
        while registrations[candidate] != nil {
            candidate &+= 1
            if candidate == 0 { candidate = 1 }
        }
        nextID = candidate &+ 1
        if nextID == 0 { nextID = 1 }
        return candidate
    }

    private func ensureEventHandlerInstalled() -> Bool {
        if eventHandlerRef != nil { return true }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData = userData, let event = event else {
                    return OSStatus(eventNotHandledErr)
                }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr, hotKeyID.signature == GlobalHotKeyCenter.signature else {
                    return OSStatus(eventNotHandledErr)
                }

                let center = Unmanaged<GlobalHotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
                let targetID = hotKeyID.id
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        center.dispatch(id: targetID)
                    }
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )

        return status == noErr && eventHandlerRef != nil
    }

    private func removeEventHandlerIfNeeded() {
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func dispatch(id: UInt32) {
        registrations[id]?.handler()
    }
}
