// AudioDeviceManager.swift
// DynamicNotch / Features / AudioRoute
//
// Thread-safe CoreAudio manager discovering available audio output endpoints
// and switching the macOS default output device programmatically.

import Foundation
import CoreAudio
import AudioToolbox
import AppKit

@MainActor
final class AudioDeviceManager: ObservableObject, ObserverLifecycleManaging {

    static let shared = AudioDeviceManager()

    @Published private(set) var outputDevices: [AudioDeviceItem] = []
    @Published private(set) var currentDefaultDevice: AudioDeviceItem? = nil
    @Published private(set) var inputDevices: [AudioDeviceItem] = []
    @Published private(set) var currentDefaultInputDevice: AudioDeviceItem? = nil
    @Published private(set) var inputVolume: Float = 0.5
    @Published private(set) var isInputMuted: Bool = false

    private var inputVolumeListenerBlock: AudioObjectPropertyListenerBlock?
    private var inputMuteListenerBlock: AudioObjectPropertyListenerBlock?
    private var trackedInputDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var preMuteInputVolume: Float = 0.5

    private var devicesListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultInputDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var refreshDebounceWorkItem: DispatchWorkItem?
    private var inputVolumeDebounceWorkItem: DispatchWorkItem?
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false

    private init() {
        refreshDevices()
        setupListeners()
    }

    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if !isLifecyclePaused {
            setupListeners()
            refreshDevices()
        }
    }

    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        refreshDebounceWorkItem?.cancel()
        refreshDebounceWorkItem = nil
        inputVolumeDebounceWorkItem?.cancel()
        inputVolumeDebounceWorkItem = nil
        removeListeners()
    }

    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            refreshDebounceWorkItem?.cancel()
            refreshDebounceWorkItem = nil
            inputVolumeDebounceWorkItem?.cancel()
            inputVolumeDebounceWorkItem = nil
            removeListeners()
        } else if isLifecycleStarted {
            setupListeners()
            refreshDevices()
        }
    }

    private func scheduleDebouncedRefresh(delay: TimeInterval = 0.10) {
        refreshDebounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.refreshDevices()
        }
        refreshDebounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func scheduleDebouncedInputVolumeRefresh(delay: TimeInterval = 0.05) {
        inputVolumeDebounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.refreshInputVolume()
        }
        inputVolumeDebounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    // MARK: - CoreAudio Device Discovery

    func refreshDevices() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        )
        guard status == noErr, dataSize > 0 else { return }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var deviceIDs = [AudioObjectID](repeating: 0, count: count)
        status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceIDs
        )
        guard status == noErr else { return }

        let defaultID = getDefaultOutputDeviceID()
        let defaultInputID = getDefaultInputDeviceID()
        var list: [AudioOutputDevice] = []
        var inList: [AudioDeviceItem] = []

        for deviceID in deviceIDs {
            let hasOut = hasOutputStreams(deviceID: deviceID)
            let hasIn = hasInputStreams(deviceID: deviceID)
            guard hasOut || hasIn else { continue }

            let name = getDeviceName(deviceID: deviceID)
            guard !name.isEmpty else { continue }

            let uid = getDeviceUID(deviceID: deviceID)
            let transport = getDeviceTransportType(deviceID: deviceID)

            if hasOut {
                list.append(AudioOutputDevice(
                    id: deviceID,
                    uid: uid,
                    name: name,
                    transportType: transport,
                    isCurrentDefault: (deviceID == defaultID)
                ))
            }

            if hasIn {
                inList.append(AudioDeviceItem(
                    id: deviceID,
                    uid: uid,
                    name: name,
                    transportType: transport,
                    isCurrentDefault: (deviceID == defaultInputID),
                    isInput: true
                ))
            }
        }

        sortOutputDevices(&list)
        if self.outputDevices != list {
            self.outputDevices = list
        }
        let newDefaultOut = list.first(where: { $0.isCurrentDefault })
        if self.currentDefaultDevice != newDefaultOut {
            self.currentDefaultDevice = newDefaultOut
        }

        sortInputDevices(&inList)
        if self.inputDevices != inList {
            self.inputDevices = inList
        }
        let newDefaultIn = inList.first(where: { $0.isCurrentDefault })
        if self.currentDefaultInputDevice != newDefaultIn {
            self.currentDefaultInputDevice = newDefaultIn
        }

        if let defaultInput = self.currentDefaultInputDevice {
            setupInputListeners(deviceID: defaultInput.id)
            refreshInputVolume()
        } else {
            removeInputListeners()
        }
    }

    private func sortOutputDevices(_ list: inout [AudioOutputDevice]) {
        // Sort: Active default device first, then built-in speakers, then alphabetical
        list.sort { d1, d2 in
            if d1.isCurrentDefault { return true }
            if d2.isCurrentDefault { return false }
            if d1.transportType == .builtIn && d2.transportType != .builtIn { return true }
            if d1.transportType != .builtIn && d2.transportType == .builtIn { return false }
            return d1.name.localizedCaseInsensitiveCompare(d2.name) == .orderedAscending
        }
    }

    private func sortInputDevices(_ inList: inout [AudioDeviceItem]) {
        inList.sort { d1, d2 in
            if d1.isCurrentDefault { return true }
            if d2.isCurrentDefault { return false }
            return d1.name.localizedCaseInsensitiveCompare(d2.name) == .orderedAscending
        }
    }

    // MARK: - Programmatic Output & Input Switching

    @discardableResult
    func setDefaultOutputDevice(_ device: AudioOutputDevice) -> Bool {
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var targetID = device.id
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddress,
            0,
            nil,
            size,
            &targetID
        )

        if status == noErr {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            var updated = outputDevices.map { item in
                AudioOutputDevice(
                    id: item.id,
                    uid: item.uid,
                    name: item.name,
                    transportType: item.transportType,
                    isCurrentDefault: (item.id == device.id),
                    isInput: item.isInput
                )
            }
            sortOutputDevices(&updated)
            if self.outputDevices != updated {
                self.outputDevices = updated
            }
            let newDefault = updated.first(where: { $0.isCurrentDefault })
            if self.currentDefaultDevice != newDefault {
                self.currentDefaultDevice = newDefault
            }
            scheduleDebouncedRefresh(delay: 0.10)
            return true
        }
        return false
    }

    @discardableResult
    func setDefaultInputDevice(_ device: AudioDeviceItem) -> Bool {
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var targetID = device.id
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddress,
            0,
            nil,
            size,
            &targetID
        )

        if status == noErr {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            var updated = inputDevices.map { item in
                AudioDeviceItem(
                    id: item.id,
                    uid: item.uid,
                    name: item.name,
                    transportType: item.transportType,
                    isCurrentDefault: (item.id == device.id),
                    isInput: item.isInput
                )
            }
            sortInputDevices(&updated)
            if self.inputDevices != updated {
                self.inputDevices = updated
            }
            let newDefault = updated.first(where: { $0.isCurrentDefault })
            if self.currentDefaultInputDevice != newDefault {
                self.currentDefaultInputDevice = newDefault
            }
            if let defaultInput = self.currentDefaultInputDevice {
                setupInputListeners(deviceID: defaultInput.id)
                refreshInputVolume()
            }
            scheduleDebouncedRefresh(delay: 0.10)
            return true
        }
        return false
    }

    // MARK: - Input Volume & Mute Controls

    func refreshInputVolume() {
        guard let defaultInput = currentDefaultInputDevice else { return }
        let deviceID = defaultInput.id

        var vol: Float = 0.5
        var size = UInt32(MemoryLayout<Float>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope:    kAudioDevicePropertyScopeInput,
            mElement:  kAudioObjectPropertyElementMain
        )

        var status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &vol)
        if status != noErr {
            addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope:    kAudioDevicePropertyScopeInput,
                mElement:  kAudioObjectPropertyElementMain
            )
            status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &vol)
        }
        if status != noErr {
            addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope:    kAudioDevicePropertyScopeInput,
                mElement:  1
            )
            status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &vol)
        }

        if status == noErr {
            let clampedVol = min(max(vol, 0.0), 1.0)
            if abs(self.inputVolume - clampedVol) > 0.001 {
                self.inputVolume = clampedVol
            }
        }

        var muteVal: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope:    kAudioDevicePropertyScopeInput,
            mElement:  kAudioObjectPropertyElementMain
        )
        var muteStatus = AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muteVal)
        if muteStatus != noErr {
            muteAddr.mElement = 1
            muteStatus = AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muteVal)
        }
        if muteStatus == noErr {
            let newMuted = (muteVal != 0)
            if self.isInputMuted != newMuted {
                self.isInputMuted = newMuted
            }
        } else {
            let inferredMuted = (self.inputVolume <= 0.001)
            if self.isInputMuted != inferredMuted {
                self.isInputMuted = inferredMuted
            }
        }
    }

    func setDefaultInputVolume(_ level: Float) {
        guard let defaultInput = currentDefaultInputDevice else { return }
        let deviceID = defaultInput.id
        var clamped = min(max(level, 0.0), 1.0)
        let size = UInt32(MemoryLayout<Float>.size)

        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope:    kAudioDevicePropertyScopeInput,
            mElement:  kAudioObjectPropertyElementMain
        )
        var status = AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &clamped)
        if status != noErr {
            addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope:    kAudioDevicePropertyScopeInput,
                mElement:  kAudioObjectPropertyElementMain
            )
            status = AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &clamped)
        }
        if status != noErr {
            addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope:    kAudioDevicePropertyScopeInput,
                mElement:  1
            )
            _ = AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &clamped)
        }

        self.inputVolume = clamped
        if isInputMuted && clamped > 0.005 {
            toggleInputMute()
        }
    }

    func toggleInputMute() {
        guard let defaultInput = currentDefaultInputDevice else { return }
        let deviceID = defaultInput.id
        let targetMuted = !isInputMuted
        var muteVal: UInt32 = targetMuted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)

        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope:    kAudioDevicePropertyScopeInput,
            mElement:  kAudioObjectPropertyElementMain
        )
        var status = AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &muteVal)
        if status != noErr {
            addr.mElement = 1
            status = AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &muteVal)
        }

        self.isInputMuted = targetMuted

        if status != noErr {
            if targetMuted {
                if inputVolume > 0.005 {
                    preMuteInputVolume = max(inputVolume, 0.25)
                }
                setDefaultInputVolume(0.0)
            } else {
                setDefaultInputVolume(max(preMuteInputVolume, 0.25))
            }
        }

        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    private func setupInputListeners(deviceID: AudioObjectID) {
        guard trackedInputDeviceID != deviceID else { return }
        removeInputListeners()
        guard deviceID != AudioObjectID(kAudioObjectUnknown) else { return }
        trackedInputDeviceID = deviceID

        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope:    kAudioDevicePropertyScopeInput,
            mElement:  kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.scheduleDebouncedInputVolumeRefresh()
            }
        }
        inputVolumeListenerBlock = block
        AudioObjectAddPropertyListenerBlock(deviceID, &addr, DispatchQueue.main, block)

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope:    kAudioDevicePropertyScopeInput,
            mElement:  kAudioObjectPropertyElementMain
        )
        let muteBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.scheduleDebouncedInputVolumeRefresh()
            }
        }
        inputMuteListenerBlock = muteBlock
        AudioObjectAddPropertyListenerBlock(deviceID, &muteAddr, DispatchQueue.main, muteBlock)
    }

    private func removeInputListeners() {
        guard trackedInputDeviceID != AudioObjectID(kAudioObjectUnknown) else { return }
        if let block = inputVolumeListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope:    kAudioDevicePropertyScopeInput,
                mElement:  kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(trackedInputDeviceID, &addr, DispatchQueue.main, block)
            inputVolumeListenerBlock = nil
        }
        if let muteBlock = inputMuteListenerBlock {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope:    kAudioDevicePropertyScopeInput,
                mElement:  kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(trackedInputDeviceID, &muteAddr, DispatchQueue.main, muteBlock)
            inputMuteListenerBlock = nil
        }
        trackedInputDeviceID = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: - CoreAudio Low-Level Helpers

    private func getDefaultOutputDeviceID() -> AudioObjectID {
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defaultDeviceID = AudioObjectID(kAudioObjectUnknown)
        var defaultSize = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddress,
            0,
            nil,
            &defaultSize,
            &defaultDeviceID
        )
        return status == noErr ? defaultDeviceID : AudioObjectID(kAudioObjectUnknown)
    }

    private func hasOutputStreams(deviceID: AudioObjectID) -> Bool {
        var streamAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var streamSize: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(
            deviceID,
            &streamAddress,
            0,
            nil,
            &streamSize
        )
        return status == noErr && streamSize > 0
    }

    private func getDefaultInputDeviceID() -> AudioObjectID {
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defaultDeviceID = AudioObjectID(kAudioObjectUnknown)
        var defaultSize = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddress,
            0,
            nil,
            &defaultSize,
            &defaultDeviceID
        )
        return status == noErr ? defaultDeviceID : AudioObjectID(kAudioObjectUnknown)
    }

    private func hasInputStreams(deviceID: AudioObjectID) -> Bool {
        var streamAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var streamSize: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(
            deviceID,
            &streamAddress,
            0,
            nil,
            &streamSize
        )
        return status == noErr && streamSize > 0
    }

    private func getDeviceName(deviceID: AudioObjectID) -> String {
        var nameAddress = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanagedName: Unmanaged<CFString>? = nil
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(
            deviceID,
            &nameAddress,
            0,
            nil,
            &nameSize,
            &unmanagedName
        )
        if status == noErr, let unmanaged = unmanagedName {
            let name = unmanaged.takeRetainedValue() as String
            return name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    private func getDeviceUID(deviceID: AudioObjectID) -> String {
        var uidAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanagedUID: Unmanaged<CFString>? = nil
        var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(
            deviceID,
            &uidAddress,
            0,
            nil,
            &uidSize,
            &unmanagedUID
        )
        if status == noErr, let unmanaged = unmanagedUID {
            let uid = unmanaged.takeRetainedValue() as String
            return uid
        }
        return ""
    }

    private func getDeviceTransportType(deviceID: AudioObjectID) -> AudioDeviceTransportType {
        var transportAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rawTransport: UInt32 = 0
        var transportSize = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(
            deviceID,
            &transportAddress,
            0,
            nil,
            &transportSize,
            &rawTransport
        )
        guard status == noErr else { return .unknown }

        switch rawTransport {
        case kAudioDeviceTransportTypeBuiltIn:
            return .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return .bluetooth
        case kAudioDeviceTransportTypeAirPlay:
            return .airPlay
        case kAudioDeviceTransportTypeUSB:
            return .usb
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return .hdmi
        default:
            return .unknown
        }
    }

    // MARK: - Hardware Event Listeners

    private func setupListeners() {
        guard devicesListenerBlock == nil else { return }
        var devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let dBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.scheduleDebouncedRefresh()
            }
        }
        devicesListenerBlock = dBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            DispatchQueue.main,
            dBlock
        )

        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let defBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.scheduleDebouncedRefresh()
            }
        }
        defaultDeviceListenerBlock = defBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddress,
            DispatchQueue.main,
            defBlock
        )

        var defaultInputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let defInBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.scheduleDebouncedRefresh()
            }
        }
        defaultInputDeviceListenerBlock = defInBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultInputAddress,
            DispatchQueue.main,
            defInBlock
        )
    }

    private func removeListeners() {
        removeInputListeners()
        if let dBlock = devicesListenerBlock {
            var devicesAddress = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &devicesAddress,
                DispatchQueue.main,
                dBlock
            )
            devicesListenerBlock = nil
        }
        if let defBlock = defaultDeviceListenerBlock {
            var defaultAddress = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &defaultAddress,
                DispatchQueue.main,
                defBlock
            )
            defaultDeviceListenerBlock = nil
        }
        if let defInBlock = defaultInputDeviceListenerBlock {
            var defaultInputAddress = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultInputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &defaultInputAddress,
                DispatchQueue.main,
                defInBlock
            )
            defaultInputDeviceListenerBlock = nil
        }
    }
}
