// NotchViewModel+Simulation.swift
// DynamicNotch / Core / Notch
//
// Simulation and diagnostic triggers invoked from Menu Bar tests and Settings previews.

import SwiftUI

extension NotchViewModel {

    // MARK: - Simulation & Diagnostic Triggers

    func simulateNowPlaying() {
        simulatedMusicTrackIndex = (simulatedMusicTrackIndex % 3) + 1
        let title: String
        let artist: String
        let album: String
        let duration: Double
        let elapsed: Double
        let color: Color

        switch simulatedMusicTrackIndex {
        case 1:
            title = "Veridis Quo"
            artist = "Daft Punk"
            album = "Discovery"
            duration = 345
            elapsed = 142
            color = Color(red: 0.98, green: 0.65, blue: 0.20) // Iconic Discovery Gold
        case 2:
            title = "Cruel Summer"
            artist = "Taylor Swift"
            album = "Lover"
            duration = 178
            elapsed = 42
            color = Color(red: 0.96, green: 0.38, blue: 0.64) // Lover Magenta / Pink
        default:
            title = "Blinding Lights"
            artist = "The Weeknd"
            album = "After Hours"
            duration = 200
            elapsed = 85
            color = Color(red: 0.92, green: 0.24, blue: 0.22) // After Hours Crimson Red
        }

        let sample = NowPlayingInfo(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsedTime: elapsed,
            artwork: nil,
            isPlaying: true,
            appName: "Music",
            accentColor: color
        )
        processLiveActivity(.nowPlaying(sample))
    }

    func simulateBatteryLow() {
        batteryObserver.debugTrigger(.low)
    }

    func simulateBatteryCharging() {
        batteryObserver.debugTrigger(.charging)
    }

    func simulateBatteryFull() {
        batteryObserver.debugTrigger(.full)
    }

    func simulateBluetoothConnected() {
        let deviceName = "AirPods Pro (2. Nesil)"
        let simulatedBattery = AirPodsBattery(left: 88, right: 100, caseLevel: 72)
        bluetoothObserver.debugTriggerConnected(name: deviceName, battery: 100, detailedBattery: simulatedBattery)
    }

    func simulateVolumeHUD() {
        handleIncoming(.volumeChange(0.75))
    }

    func simulateBrightnessHUD() {
        handleIncoming(.brightnessChange(0.70))
    }

    func simulateKeyboardBrightnessHUD() {
        let level = keyboardBrightnessObserver.readCurrentBrightness() ?? 0.625
        handleIncoming(.keyboardBrightnessChange(level))
    }

    func simulateDualBrightness() {
        handleIncoming(.brightnessChange(0.75))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.handleIncoming(.keyboardBrightnessChange(0.50))
        }
    }

    func simulateTripleCollision() {
        // 1. Simulate active Now Playing (Music)
        simulateNowPlaying()
        // 2. Start active Timer (5 Dakika)
        timerObserver.startTimer(duration: 300, title: "5 Dakika")

        // 3. 0.4s later: Trigger Volume HUD in the main notch
        // -> Primary Live Activity (Music) steps to Right Satellite Orb
        // -> Secondary Live Activity (Timer) steps to Left Satellite Orb
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.40) { [weak self] in
            self?.handleIncoming(.volumeChange(0.65))

            // 4. 0.7s later: Trigger automatic Display Brightness HUD
            // -> Displaces Timer on the Left Satellite Orb temporarily with Display Brightness!
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.70) { [weak self] in
                self?.handleIncoming(.brightnessChange(0.40))
            }
        }
    }

    func simulateMuted() {
        simulatedMuteState.toggle()
        handleIncoming(.muted(simulatedMuteState))
    }

    func simulateFocusChanged() {
        simulatedFocusState.toggle()
        handleIncoming(.focusChanged(simulatedFocusState))
    }

    func simulateWifiConnected() {
        let currentSSID = networkObserver.resolveCurrentSSID()
        let ssidToUse = currentSSID.isEmpty ? "Superonline_5G_Fiber" : currentSSID
        handleIncoming(.wifiConnected(ssidToUse))
    }

    func simulateVPNConnected() {
        let sampleDate = Date().addingTimeInterval(-515) // 08:35 uptime
        networkObserver.setSimulatedVPN(tunnelName: "WireGuard (TR-IST)", connectedDate: sampleDate)
        handleIncoming(.vpnConnected("WireGuard (TR-IST)", sampleDate))
    }

    func simulateDownload() {
        simulatedDownloadStep = (simulatedDownloadStep % 3) + 1
        let filename: String
        let progress: Double
        let downloaded: Int64
        let total: Int64
        let speed: Double

        switch simulatedDownloadStep {
        case 1:
            filename   = "FinalCutPro_AssetPack_4K.mov"
            progress   = 0.64
            downloaded = 1_374_389_534
            total      = 2_147_483_648
            speed      = 13_421_772.0 // 12.8 MB/s
        case 2:
            filename   = "Xcode_16_Release_Candidate.dmg"
            progress   = 0.82
            downloaded = 4_398_046_511
            total      = 5_368_709_120
            speed      = 25_165_824.0 // 24.0 MB/s
        default:
            filename   = "DynamicNotch_DesignAssets.zip"
            progress   = 0.45
            downloaded = 235_929_600
            total      = 524_288_000
            speed      = 8_388_608.0 // 8.0 MB/s
        }

        let item = DownloadItem(
            id: "sim-download",
            filename: filename,
            progress: progress,
            totalBytes: total,
            downloadedBytes: downloaded,
            speedBytesPerSec: speed,
            sourceFolderName: "Downloads"
        )
        processLiveActivity(.download(item))
    }

    func simulateTimer() {
        timerObserver.startTimer(duration: 120, title: "Çay Molası")
    }

    func simulateNoInternet() {
        networkObserver.simulateNoInternet()
        handleIncoming(.noInternet)
    }

    func simulateAccessibilityPermissionAlert() {
        toggleSpotifyPermissionDialog()
    }

    func simulateScreenshot() {
        screenshotObserver.simulateScreenshot()
    }

    func simulateScreenRecordingToggle() {
        screenRecordingObserver.simulateScreenRecordingToggle()
    }

    func simulateCalendarUpcomingAlert() {
        let dummy = CalendarManager.shared.simulateUpcomingMeeting(minutesUntilStart: 10)
        handleIncoming(.calendarAlert(dummy))
    }

    func simulateCalendarActiveLiveActivity() {
        let dummy = CalendarManager.shared.simulateActiveMeeting()
        handleIncoming(.calendarEvent(dummy))
    }

    func simulateHotspotConnected(batteryLevel: Int? = nil) {
        let dummy = HotspotManager.shared.simulateHotspot(batteryLevel: batteryLevel)
        handleIncoming(.hotspot(dummy))
    }

    func simulateHotspotUnknownBattery() {
        let dummy = HotspotManager.shared.simulateHotspotUnknownBattery()
        handleIncoming(.hotspot(dummy))
    }

    func simulateHotspotLowBattery() {
        let dummy = HotspotManager.shared.simulateLowBattery(batteryLevel: 15)
        handleIncoming(.hotspotLowBattery(dummy))
    }
}
