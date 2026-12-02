// NotchViewModel+Observers.swift
// DynamicNotch / Core / Notch
//
// Staged system observer Combine bindings, preference reload, lifecycle/pause sync, and shutdown.

import SwiftUI
import Combine

extension NotchViewModel {

    // MARK: - UserDefaults Preference Sync

    func reloadPreferencesFromUserDefaults(triggerLifecycleSync: Bool = true) {
        let changed = settingsStore.reloadFromUserDefaults()
        if triggerLifecycleSync && changed {
            syncObserverLifecycles()
        }
    }

    // MARK: - Observer Bindings

    /// Stage 0 (Launch-Critical): Essential HUD listeners needed before the first interactive frame.
    func bindCriticalObservers() {

        // 1d. Volume HUD Audio Route Picker Horizontal Resize
        NotificationCenter.default.publisher(for: VolumeHUDViewModel.notchVolumeAudioRouteToggleRequested)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.toggleVolumeAudioRoute()
            }
            .store(in: &cancellables)

        VolumeHUDViewModel.shared.bind(to: volumeObserver)

        // 2. Battery Events (Alert)
        batteryObserver.$event
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .sink { [weak self] event in
                guard let self, self.showBattery else { return }
                switch event {
                case .charging: self.handleIncoming(.batteryCharging)
                case .low:      self.handleIncoming(.batteryLow)
                case .full:     self.handleIncoming(.batteryFull)
                }
            }
            .store(in: &cancellables)

        // 4. Volume Changes (Alert - debounced 50ms)
        volumeObserver.$volumeChangeEvent
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
            .sink { [weak self] vol in
                guard let self, self.showVolume else { return }
                if self.isWithinControlCenterSliderSuppression || self.isWithinNowPlayingVolumeSuppression { return }
                self.handleIncoming(.volumeChange(vol))
            }
            .store(in: &cancellables)

        // 4b. Mute / Unmute Events (Alert)
        volumeObserver.$muteChangeEvent
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .sink { [weak self] isMuted in
                guard let self, self.showVolume else { return }
                if self.isWithinControlCenterSliderSuppression || self.isWithinNowPlayingVolumeSuppression { return }
                if isMuted {
                    self.handleIncoming(.muted(true))
                } else {
                    self.handleIncoming(.volumeChange(self.volumeObserver.volume))
                }
            }
            .store(in: &cancellables)

        // 11. Lock Screen State Observer
        lockScreenObserver.$isLocked
            .receive(on: DispatchQueue.main)
            .sink { [weak self] locked in
                guard let self else { return }
                self.handleScreenLockChanged(locked)
            }
            .store(in: &cancellables)
    }

    /// Stage 1 (Next RunLoop Turn): Lightweight secondary hardware and clipboard observers.
    func bindStage1Observers() {

        // 3. Bluetooth Events (Alert)
        bluetoothObserver.$event
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .sink { [weak self] event in
                guard let self, self.showBluetooth else { return }
                switch event {
                case .connected(let name):    self.handleIncoming(.bluetoothConnected(name))
                case .disconnected(let name): self.handleIncoming(.bluetoothDisconnected(name))
                }
            }
            .store(in: &cancellables)

        // 4c. Display Brightness Changes (Alert - debounced 35ms)
        brightnessObserver.$brightnessChangeEvent
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .debounce(for: .milliseconds(35), scheduler: DispatchQueue.main)
            .sink { [weak self] b in
                guard let self, self.showBrightness else { return }
                if self.isWithinControlCenterSliderSuppression { return }
                // Suppress automatic OS brightness adjustments triggered by connecting or
                // disconnecting the power adapter ("Slightly dim display on battery")
                if self.batteryObserver.isWithinPowerTransitionCooldown {
                    return
                }
                self.handleIncoming(.brightnessChange(b))
            }
            .store(in: &cancellables)

        // 4d. Keyboard Backlight Brightness Changes (Alert - debounced 35ms)
        keyboardBrightnessObserver.$brightnessChangeEvent
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .debounce(for: .milliseconds(35), scheduler: DispatchQueue.main)
            .sink { [weak self] b in
                guard let self, self.showKeyboardBrightness else { return }
                if self.isWithinControlCenterSliderSuppression { return }
                self.handleIncoming(.keyboardBrightnessChange(b))
            }
            .store(in: &cancellables)

        // 8. Do Not Disturb / Focus Mode Changes (Alert)
        focusObserver.$focusChangeEvent
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .sink { [weak self] isActive in
                guard let self else { return }
                self.handleIncoming(.focusChanged(isActive))
            }
            .store(in: &cancellables)

        // 10. Clipboard History Manager (Alert)
        clipboardObserver.$lastCopiedItem
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.showClipboard else { return }
                if self.isExpanded && (self.displayedContent == .cameraMirror || self.currentAlert == .cameraMirror) {
                    return
                }
                let items = self.clipboardObserver.clipboardItems
                guard !items.isEmpty else { return }
                self.handleIncoming(.clipboard(items))
            }
            .store(in: &cancellables)
    }

    /// Stage 2 (+0.35s): Heavyweight media, filesystem indexing, subprocess, calendar, hotspot & Wi-Fi observers.
    func bindStage2Observers() {

        // 1. Now Playing (LiveActivity)
        mediaObserver.onAccessibilityPermissionRequired = { [weak self] in
            self?.handleIncoming(.accessibilityPermissionRequired)
        }

        mediaObserver.$currentTrack
            .receive(on: DispatchQueue.main)
            .sink { [weak self] track in
                guard let self else { return }
                if let track, self.showNowPlaying {
                    self.handleIncoming(.nowPlaying(track))
                } else {
                    self.endLiveActivity(ofKind: .nowPlaying)
                }
            }
            .store(in: &cancellables)

        // 1b. Now Playing Synchronized Lyrics Drawer Resize
        NotificationCenter.default.publisher(for: .notchLyricsToggleRequested)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.toggleNowPlayingLyrics()
            }
            .store(in: &cancellables)

        // 1c. Now Playing Audio Route Picker Drawer Resize
        NotificationCenter.default.publisher(for: .notchAudioRouteToggleRequested)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.toggleNowPlayingAudioRoute()
            }
            .store(in: &cancellables)

        // 1c2. Now Playing Volume Drawer Resize
        NotificationCenter.default.publisher(for: .notchNowPlayingVolumeToggleRequested)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.toggleNowPlayingVolume()
            }
            .store(in: &cancellables)

        // 5. Downloads (LiveActivity)
        downloadObserver.$activeDownloads
            .receive(on: DispatchQueue.main)
            .sink { [weak self] downloads in
                guard let self else { return }
                if let first = downloads.first, self.showDownloads {
                    self.handleIncoming(.download(primary: first, all: downloads))
                } else {
                    self.endLiveActivity(ofKind: .download)
                }
            }
            .store(in: &cancellables)

        // 6. Network Events (Wi-Fi / VPN Alert / No Internet)
        networkObserver.$hasInternetConnection
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hasInternet in
                guard let self, hasInternet else { return }
                self.clearOfflineNetworkAlerts()
            }
            .store(in: &cancellables)

        networkObserver.$isConnectedToWifi
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isWifi in
                guard let self, isWifi else { return }
                self.clearOfflineNetworkAlerts()
            }
            .store(in: &cancellables)

        networkObserver.$event
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .sink { [weak self] event in
                guard let self else { return }
                switch event {
                case .wifiConnected(let ssid):
                    self.clearOfflineNetworkAlerts(suppressHide: true)
                    self.handleIncoming(.wifiConnected(ssid))
                case .wifiDisconnected:
                    guard !self.networkObserver.isConnectedToWifi else { return }
                    self.handleIncoming(.wifiDisconnected)
                case .vpnConnected(let tunnelName, let connectedDate):
                    self.clearOfflineNetworkAlerts(suppressHide: true)
                    self.handleIncoming(.vpnConnected(tunnelName, connectedDate))
                case .noInternet:
                    guard !self.networkObserver.hasInternetConnection else { return }
                    self.handleIncoming(.noInternet)
                case .internetRestored:
                    self.clearOfflineNetworkAlerts(suppressHide: true)
                    let ssid = self.networkObserver.wifiSSID
                    if self.networkObserver.isConnectedToWifi {
                        self.handleIncoming(.wifiConnected(ssid))
                    } else if self.networkObserver.isVPNActive {
                        let tunnel = self.networkObserver.vpnTunnelName
                        let date = self.networkObserver.vpnConnectedDate ?? Date()
                        self.handleIncoming(.vpnConnected(tunnel, date))
                    } else if self.networkObserver.hasInternetConnection {
                        let defaultName = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Wi-Fi Ağı" : "Wi-Fi Network"
                        self.handleIncoming(.wifiConnected(ssid.isEmpty ? defaultName : ssid))
                    } else {
                        self.clearOfflineNetworkAlerts(suppressHide: false)
                    }
                }
            }
            .store(in: &cancellables)

        // 7. Screen Recording (LiveActivity)
        screenRecordingObserver.$isRecording
            .receive(on: DispatchQueue.main)
            .dropFirst()
            .sink { [weak self] isRecording in
                guard let self else { return }
                if isRecording {
                    let startDate = self.screenRecordingObserver.recordingStartDate ?? Date()
                    self.handleIncoming(.screenRecording(startDate))
                } else if self.activeScreenRecordingActivity != nil {
                    self.endLiveActivity(ofKind: .screenRecording)
                }
            }
            .store(in: &cancellables)

        // 9. Countdown Timer & Pomodoro (LiveActivity)
        timerObserver.$activeTimer
            .receive(on: DispatchQueue.main)
            .sink { [weak self] timerItem in
                guard let self else { return }
                if let timerItem, self.showTimer {
                    self.handleIncoming(.timer(timerItem))
                } else {
                    self.endLiveActivity(ofKind: .timer)
                }
            }
            .store(in: &cancellables)

        // 12. Screenshot Events (Alert)
        screenshotObserver.$screenshotEvent
            .receive(on: DispatchQueue.main)
            .compactMap { $0 }
            .sink { [weak self] item in
                guard let self, self.showScreenshots else { return }
                self.handleIncoming(.screenshot(item))
            }
            .store(in: &cancellables)

        // 13. External Drives (LiveActivity & Eject Alerts)
        ExternalDriveManager.shared.$mountedDrives
            .receive(on: DispatchQueue.main)
            .sink { [weak self] drives in
                guard let self else { return }
                guard self.showExternalDrives else {
                    self.endLiveActivity(ofKind: .externalDrive)
                    return
                }
                if !drives.isEmpty {
                    self.handleIncoming(.externalDrive(drives))
                } else {
                    self.endLiveActivity(ofKind: .externalDrive)
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .externalDriveDidEject)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self, self.showExternalDrives else { return }
                let name = note.userInfo?["driveName"] as? String ?? "Harici Sürücü"
                let success = note.userInfo?["success"] as? Bool ?? true
                self.handleIncoming(.externalDriveEjected(name: name, success: success))
            }
            .store(in: &cancellables)

        // 14. Calendar Events (LiveActivity & Imminent Meeting Alerts)
        CalendarManager.shared.$activeOrNextEvent
            .combineLatest(CalendarManager.shared.$isMeetingActiveOrImminent)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event, isImminent in
                guard let self else { return }
                guard self.showCalendarEvents, let event else {
                    self.endLiveActivity(ofKind: .calendarEvent)
                    return
                }
                if isImminent {
                    self.handleIncoming(.calendarEvent(event))
                } else {
                    self.endLiveActivity(ofKind: .calendarEvent)
                }
            }
            .store(in: &cancellables)

        CalendarManager.shared.onEventAlertTriggered = { [weak self] event in
            guard let self, self.showCalendarEvents else { return }
            self.handleIncoming(.calendarAlert(event))
        }

        // 15. Hotspot & Tethered iPhone Battery (LiveActivity & Low Battery Alerts)
        HotspotManager.shared.$currentHotspot
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hotspot in
                guard let self else { return }
                guard self.showHotspotBattery, let hotspot else {
                    self.endLiveActivity(ofKind: .hotspot)
                    return
                }
                self.handleIncoming(.hotspot(hotspot))
            }
            .store(in: &cancellables)

        HotspotManager.shared.onLowBatteryAlertTriggered = { [weak self] hotspot in
            guard let self, self.showHotspotBattery else { return }
            self.handleIncoming(.hotspotLowBattery(hotspot))
        }
    }

    // MARK: - Centralized Observer Lifecycle Management

    private func applyLifecycle(_ target: ObserverLifecycleManaging, shouldRun: Bool) {
        if shouldRun {
            target.start()
        } else {
            target.stop()
        }
    }

    func syncObserverLifecycles() {
        guard !isShuttingDown else { return }
        let enabled = isNotchEnabled

        // Stage 0: Launch-critical observers
        applyLifecycle(batteryObserver, shouldRun: enabled && showBattery)
        applyLifecycle(volumeObserver, shouldRun: enabled && showVolume)

        // Stage 1: Lightweight hardware and clipboard observers
        if hasStartedStage1Services {
            applyLifecycle(bluetoothObserver, shouldRun: enabled && showBluetooth)
            applyLifecycle(brightnessObserver, shouldRun: enabled && showBrightness)
            applyLifecycle(keyboardBrightnessObserver, shouldRun: enabled && showKeyboardBrightness)
            applyLifecycle(clipboardObserver, shouldRun: enabled && showClipboard)
            applyLifecycle(focusObserver, shouldRun: enabled)
            applyLifecycle(AudioDeviceManager.shared, shouldRun: enabled)
        }

        // Stage 2: Heavyweight media, filesystem, subprocess & network observers
        if hasStartedStage2Services {
            applyLifecycle(mediaObserver, shouldRun: enabled && showNowPlaying)
            applyLifecycle(downloadObserver, shouldRun: enabled && showDownloads)
            applyLifecycle(timerObserver, shouldRun: enabled && showTimer)
            applyLifecycle(screenshotObserver, shouldRun: enabled && showScreenshots)
            applyLifecycle(networkObserver, shouldRun: enabled)
            applyLifecycle(screenRecordingObserver, shouldRun: enabled)
            applyLifecycle(ExternalDriveManager.shared, shouldRun: enabled && showExternalDrives)
            applyLifecycle(CalendarManager.shared, shouldRun: enabled && showCalendarEvents)
            applyLifecycle(HotspotManager.shared, shouldRun: enabled && showHotspotBattery)
        }

        if !enabled {
            dismiss()
            endLiveActivity(ofKind: .nowPlaying)
            endLiveActivity(ofKind: .download)
            endLiveActivity(ofKind: .timer)
            endLiveActivity(ofKind: .externalDrive)
            endLiveActivity(ofKind: .calendarEvent)
            endLiveActivity(ofKind: .hotspot)
            endLiveActivity(ofKind: .screenRecording)
        } else {
            if !showNowPlaying { endLiveActivity(ofKind: .nowPlaying) }
            if !showDownloads { endLiveActivity(ofKind: .download) }
            if !showTimer { endLiveActivity(ofKind: .timer) }
            if !showExternalDrives { endLiveActivity(ofKind: .externalDrive) }
            if !showCalendarEvents { endLiveActivity(ofKind: .calendarEvent) }
            if !showHotspotBattery { endLiveActivity(ofKind: .hotspot) }
        }

        syncObserverPauseStates()
    }

    func syncObserverPauseStates() {
        guard !isShuttingDown else { return }
        let sleepOrLock = isSystemDisplayAsleep || isScreenLocked

        batteryObserver.setPaused(sleepOrLock)
        volumeObserver.setPaused(sleepOrLock)

        if hasStartedStage1Services {
            clipboardObserver.setPaused(sleepOrLock)
            brightnessObserver.setPaused(sleepOrLock)
            keyboardBrightnessObserver.setPaused(sleepOrLock)
            focusObserver.setPaused(sleepOrLock)
            bluetoothObserver.setPaused(sleepOrLock)
            AudioDeviceManager.shared.setPaused(sleepOrLock)
        }

        if hasStartedStage2Services {
            let pauseMedia = isSystemDisplayAsleep || (isScreenLocked && mediaObserver.currentTrack?.isPlaying != true)
            mediaObserver.setPaused(pauseMedia)
            screenshotObserver.setPaused(sleepOrLock)
            downloadObserver.setPaused(sleepOrLock)
            screenRecordingObserver.setPaused(sleepOrLock)
            timerObserver.setPaused(sleepOrLock)
            CalendarManager.shared.setPaused(sleepOrLock)
            HotspotManager.shared.setPaused(sleepOrLock)
            ExternalDriveManager.shared.setPaused(sleepOrLock)
            networkObserver.setPaused(sleepOrLock)
        }
    }

    func stopAllObserversForShutdown() {
        var startedObservers: [ObserverLifecycleManaging] = [
            batteryObserver,
            volumeObserver
        ]

        if hasStartedStage1Services {
            let stage1Observers: [ObserverLifecycleManaging] = [
                bluetoothObserver,
                brightnessObserver,
                keyboardBrightnessObserver,
                clipboardObserver,
                focusObserver,
                AudioDeviceManager.shared
            ]
            startedObservers.append(contentsOf: stage1Observers)
        }

        if hasStartedStage2Services {
            let stage2Observers: [ObserverLifecycleManaging] = [
                mediaObserver,
                downloadObserver,
                timerObserver,
                screenshotObserver,
                networkObserver,
                screenRecordingObserver,
                ExternalDriveManager.shared,
                CalendarManager.shared,
                HotspotManager.shared
            ]
            startedObservers.append(contentsOf: stage2Observers)
        }

        for observer in startedObservers {
            observer.stop()
        }
    }

    /// Cleanly terminates all active observers, background subprocesses, timers, and temporary caches on quit.
    func shutdown() {
        guard !isShuttingDown else { return }
        isShuttingDown = true

        stage1StartupWorkItem?.cancel()
        stage1StartupWorkItem = nil
        stage2StartupWorkItem?.cancel()
        stage2StartupWorkItem = nil

        dismissTimer?.cancel()
        dismissTimer = nil
        hoverExitTimer?.cancel()
        hoverExitTimer = nil
        leftSatelliteDismissTimer?.cancel()
        leftSatelliteDismissTimer = nil
        rightSatelliteDismissTimer?.cancel()
        rightSatelliteDismissTimer = nil
        cleanupWorkItem?.cancel()
        cleanupWorkItem = nil
        compactSwapWorkItem?.cancel()
        compactSwapWorkItem = nil
        expandedUnmountWorkItem?.cancel()
        expandedUnmountWorkItem = nil
        compactUnmountWorkItem?.cancel()
        compactUnmountWorkItem = nil

        for timer in liveActivityRetentionTimers.values {
            timer.cancel()
        }
        liveActivityRetentionTimers.removeAll()
        cancellables.removeAll()

        stopAllObserversForShutdown()
        if hasStartedStage2Services {
            timerObserver.shutdown()
        }
        lockScreenObserver.stop()

        if ShortcutsWidgetManager.hasInitialized {
            ShortcutsWidgetManager.shared.cancelAllActiveProcesses()
        }
        if CameraCaptureManager.hasInitialized {
            CameraCaptureManager.shared.stopSession()
        }

        cleanupTemporaryFilesOnShutdown()
    }

    private func cleanupTemporaryFilesOnShutdown() {
        TempFileJanitor.cleanAllOwnedTempFiles()
    }
}
