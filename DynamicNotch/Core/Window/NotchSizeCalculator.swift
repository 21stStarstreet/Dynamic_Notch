// NotchSizeCalculator.swift
// DynamicNotch / Core / Window
//
// Runtime dynamic sizing engine for the expanded notch window.
//
// Horizontal Budget
// ─────────────────
// In Expanded mode, `NotchShape` has outward top ears of `expandedTopEarRadius = 14pt`
// on each side, and `NotchContainerView` adds `18pt` inner margin inside each
// vertical wall (`14 + 18 = 32pt` per side, `64pt` total horizontal padding).
// Every content type's intrinsic width is summed with `horizontalPadding (64pt)`
// and clamped to `[minExpandedWidth, screen.width × 0.60]`.

import AppKit

@MainActor
struct NotchSizeCalculator {

    // MARK: - Layout Constants

    /// Horizontal padding for rich LiveActivity cards:
    /// 28pt left (14pt ear + 14pt inner margin) + 28pt right = 56pt total.
    static let liveActivityHorizontalPadding: CGFloat = 56.0

    /// Horizontal padding for compact system alerts & HUDs:
    /// 26pt left (12pt ear + 14pt inner margin) + 26pt right = 52pt total.
    static let alertHorizontalPadding: CGFloat = 52.0

    /// Dimensions for the 2-finger swipe Quick Action Menu capsule (dynamically computed)
    static var quickActionMenuWidth: CGFloat {
        QuickActionMenuGeometryEngine.calculate().totalBodyWidth
    }
    static var quickActionMenuBodyHeight: CGFloat {
        QuickActionMenuGeometryEngine.calculate().totalBodyHeight
    }

    static let maxScreenFraction: CGFloat = 0.60

    private static let titleFont         = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let mediumFont        = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    private static let hudHeaderFont     = NSFont.systemFont(ofSize: 12, weight: .medium)
    private static let subtitleFont      = NSFont.systemFont(ofSize: 11, weight: .medium)
    private static let calendarBadgeFont = NSFont.systemFont(ofSize: 11, weight: .bold)
    private static let badgeFont         = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .bold)

    // MARK: - Public API

    static func dynamicSize(
        for content: NotchState.ContentType,
        screen: NSScreen? = nil
    ) -> CGSize {
        let screen = screen ?? ScreenHelper.targetScreen
        let isFloating      = NotchPositionCalculator.isFloatingCapsule(for: screen)
        if isFloating {
            return floatingExpandedSize(for: content, screen: screen)
        }
        let baseNotchWidth  = NotchPositionCalculator.notchBaseWidth(for: screen)
        let compactWidth    = NotchPositionCalculator.compactFrame(for: screen).width
        let maxWidth        = screen.frame.width * maxScreenFraction
        let topCutoutHeight = isFloating ? 14.0 : NotchPositionCalculator.effectiveNotchHeight(for: screen)

        if case .welcomeGreeting = content {
            if isFloating {
                let w: CGFloat = 320.0
                let h: CGFloat = 100.0
                return CGSize(width: w, height: h)
            } else {
                let w = max(baseNotchWidth + 140.0, 360.0)
                let bodyH: CGFloat = 116.0
                let h = topCutoutHeight + bodyH
                return CGSize(width: ceil(w), height: ceil(h))
            }
        }

        let (rawWidth, bodyHeight) = intrinsicSize(for: content, screen: screen)
        let totalHeight = bodyHeight + topCutoutHeight

        if content.prefersCompactPresentation && !VolumeHUDViewModel.shared.isAudioRouteExpanded {
            // Keep the exact horizontal width of the compact state when expanding on hover!
            return CGSize(width: ceil(compactWidth), height: ceil(totalHeight))
        }

        let hPadding: CGFloat
        let minWidth: CGFloat

        if case .clipboard = content {
            hPadding = isFloating ? 32.0 : 60.0
            minWidth = max(baseNotchWidth + 60.0, 380.0)
        } else if case .shelf = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 360.0)
        } else if case .externalDrive = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 370.0)
        } else if case .calendarEvent = content {
            hPadding = 56.0
            minWidth = max(baseNotchWidth + 60.0, 380.0)
        } else if case .calendarAlert = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 330.0)
        } else if case .hotspot = content {
            hPadding = 56.0
            minWidth = max(baseNotchWidth + 56.0, 360.0)
        } else if case .hotspotLowBattery = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 330.0)
        } else if case .noInternet = content {
            hPadding = 56.0
            minWidth = max(baseNotchWidth + 56.0, 344.0)
        } else if case .quickNote = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 380.0)
        } else if case .quickNoteSaved = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 300.0)
        } else if case .quickReminder = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 416.0)
        } else if case .quickReminderSaved = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 300.0)
        } else if case .shortcutRunning = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 56.0, 324.0)
        } else if case .shortcutCompleted(let item) = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 54.0, item.trimmedOutput != nil ? 356.0 : 300.0)
        } else if case .scribble = content {
            hPadding = 30.0
            minWidth = max(baseNotchWidth + 60.0, 440.0)
        } else if case .accessibilityPermissionRequired = content {
            hPadding = 0.0
            minWidth = max(baseNotchWidth + 40.0, 276.0)
        } else if case .spotifyAuthorized = content {
            hPadding = 24.0
            minWidth = max(baseNotchWidth + 24.0, 220.0)
        } else if case .timerSetup = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 348.0)
        } else if case .timer = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 348.0)
        } else if case .screenshot = content {
            hPadding = 120.0
            minWidth = max(baseNotchWidth + 140.0, 364.0)
        } else if case .onboarding = content {
            hPadding = 0.0
            minWidth = max(baseNotchWidth + 80.0, 340.0)
        } else if case .bluetoothConnected(let name) = content, AirPodsModel(deviceName: name).supportsFullAnimation {
            hPadding = 64.0
            minWidth = max(baseNotchWidth + 110.0, 340.0)
        } else if content.isLiveActivity {
            hPadding = liveActivityHorizontalPadding
            minWidth = max(compactWidth + 44.0, 348.0)
        } else if case .emptySquareMenu = content {
            let metrics = QuickActionMenuGeometryEngine.calculate(screen: screen)
            let canvasMaxWidth = NotchPositionCalculator.fixedCanvasFrame(for: screen).width - 8.0
            let effectiveMaxWidth = min(canvasMaxWidth, screen.frame.width * 0.70)
            hPadding = 0.0
            minWidth = metrics.totalBodyWidth
            let menuHeight = isFloating ? metrics.floatingBodyHeight : metrics.totalPanelHeight
            let clampedWidth = min(effectiveMaxWidth, max(minWidth, rawWidth + hPadding))
            return CGSize(width: ceil(clampedWidth), height: ceil(menuHeight))
        } else if case .cameraMirror = content {
            hPadding = 0.0
            minWidth = isFloating ? 440.0 : 468.0
        } else {
            hPadding = alertHorizontalPadding
            minWidth = max(baseNotchWidth + 64.0, 248.0)
        }

        let clampedWidth = min(maxWidth, max(minWidth, rawWidth + hPadding))

        return CGSize(width: ceil(clampedWidth), height: ceil(totalHeight))
    }

    /// Expanded sizing tailored exclusively for Floating Island mode (zero top cutout clearance,
    /// symmetric vertical/horizontal edge margins matching `NotchContainerView`).
    private static func floatingExpandedSize(
        for content: NotchState.ContentType,
        screen: NSScreen
    ) -> CGSize {
        let maxWidth = screen.frame.width * maxScreenFraction
        let width: CGFloat
        let height: CGFloat

        switch content {
        case .welcomeGreeting:
            return CGSize(width: 320.0, height: 100.0)

        case .emptySquareMenu:
            let metrics = QuickActionMenuGeometryEngine.calculate(screen: screen)
            let canvasMaxWidth = NotchPositionCalculator.fixedCanvasFrame(for: screen).width - 8.0
            let effectiveMaxWidth = min(canvasMaxWidth, screen.frame.width * 0.70)
            let clampedWidth = min(effectiveMaxWidth, metrics.totalBodyWidth)
            return CGSize(width: ceil(clampedWidth), height: ceil(metrics.floatingBodyHeight))

        case .cameraMirror:
            return CGSize(width: 440.0, height: 328.0)

        case .clipboard(let items):
            let internalH: CGFloat = items.isEmpty ? 148.0 : (items.count == 1 ? 156.0 : 196.0)
            width = min(maxWidth, max(380.0, 428.0 + 32.0))
            height = internalH + 32.0

        case .nowPlaying:
            let baseRaw: CGFloat = 354.0
            let hPadding: CGFloat = 32.0
            let baseHeight: CGFloat = 126.0
            if NowPlayingViewModel.shared.isLyricsExpanded {
                height = baseHeight + 140.0
            } else if NowPlayingViewModel.shared.isAudioRouteExpanded {
                let deviceCount = max(1, AudioDeviceManager.shared.outputDevices.count)
                let drawerHeight = min(CGFloat(deviceCount) * 38.0 + 48.0, 190.0)
                height = baseHeight + drawerHeight
            } else if NowPlayingViewModel.shared.isVolumeExpanded {
                height = baseHeight + 70.0
            } else {
                height = baseHeight
            }
            width = min(maxWidth, max(348.0, baseRaw + hPadding))

        case .screenshot:
            width = min(maxWidth, 280.0)
            height = 234.0

        case .bluetoothConnected(let name):
            if AirPodsModel(deviceName: name).supportsFullAnimation {
                width = min(maxWidth, 304.0)
                height = 224.0
            } else {
                let (rawW, _) = intrinsicSize(for: content, screen: screen)
                width = min(maxWidth, max(248.0, rawW + 28.0))
                height = 60.0
            }

        case .timer:
            width = min(maxWidth, 328.0)
            height = 72.0

        case .timerSetup:
            width = min(maxWidth, 328.0)
            height = 82.0

        case .scribble:
            width = min(maxWidth, 440.0)
            height = 193.0

        case .quickNote:
            width = min(maxWidth, 380.0)
            height = 158.0

        case .quickReminder:
            width = min(maxWidth, 444.0)
            height = 144.0

        case .noInternet:
            width = min(maxWidth, 380.0)
            height = 116.0

        case .shelf:
            let itemCount = ShelfManager.shared.items.count
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(360.0, rawW + 24.0))
            height = itemCount == 0 ? 106.0 : 146.0

        case .externalDrive(let drives):
            let count = max(1, drives.count)
            let rawW: CGFloat = count > 1 ? 380.0 : 360.0
            width = min(maxWidth, max(370.0, rawW + 30.0))
            height = min(CGFloat(count) * 56.0 + 22.0 + 30.0, 248.0)

        case .hotspot:
            let (rawW, bodyH) = intrinsicSize(for: content, screen: screen)
            let contentH = bodyH - 24.0
            width = min(maxWidth, max(384.0, rawW + 28.0))
            height = contentH + 28.0

        case .calendarEvent:
            let (rawW, bodyH) = intrinsicSize(for: content, screen: screen)
            let contentH = bodyH - 24.0
            width = min(maxWidth, max(376.0, rawW + 28.0))
            height = contentH + 28.0

        case .accessibilityPermissionRequired:
            width = min(maxWidth, 276.0)
            height = 188.0

        case .spotifyAuthorized:
            width = min(maxWidth, 220.0)
            height = 86.0

        case .onboarding:
            let (rawW, bodyH) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(340.0, rawW))
            height = bodyH + 4.0

        case .volumeChange, .muted:
            let (rawW, routeBodyH) = intrinsicSize(for: content, screen: screen)
            if VolumeHUDViewModel.shared.isAudioRouteExpanded {
                width = min(maxWidth, rawW + 30.0)
                height = routeBodyH + 8.0
            } else {
                width = min(maxWidth, max(250.0, rawW + 28.0))
                height = 72.0
            }

        case .brightnessChange, .keyboardBrightnessChange:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(250.0, rawW + 28.0))
            height = 68.0

        case .download(_, let all):
            let (rawW, bodyH) = intrinsicSize(for: content, screen: screen)
            let count = max(1, all.count)
            width = min(maxWidth, max(280.0, rawW + 28.0))
            height = count <= 1 ? 68.0 : (bodyH - 18.0 + 28.0)

        case .batteryCharging:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(236.0, rawW + 28.0))
            height = 58.0

        case .batteryFull:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(256.0, rawW + 28.0))
            height = 60.0

        case .batteryLow:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(296.0, rawW + 28.0))
            height = 70.0

        case .focusChanged:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(248.0, rawW + 28.0))
            height = 58.0

        case .screenRecording:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(308.0, rawW + 28.0))
            height = 60.0

        case .calendarAlert, .hotspotLowBattery:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(310.0, rawW + 28.0))
            height = 64.0

        case .shortcutCompleted(let item):
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(item.trimmedOutput != nil ? 344.0 : 288.0, rawW + 28.0))
            height = item.trimmedOutput != nil ? 88.0 : 60.0

        case .bluetoothDisconnected,
             .wifiConnected,
             .wifiDisconnected,
             .vpnConnected,
             .externalDriveEjected,
             .quickNoteSaved,
             .quickReminderSaved,
             .shortcutRunning:
            let (rawW, _) = intrinsicSize(for: content, screen: screen)
            width = min(maxWidth, max(248.0, rawW + 28.0))
            height = 60.0
        }

        return CGSize(width: ceil(width), height: ceil(height))
    }

    // MARK: - Per-Content Proportional Layout

    /// Returns `(rawContentWidth, bodyHeightBelowCutout)` before horizontal padding and clamping.
    /// Every `bodyHeightBelowCutout` is strictly derived from:
    ///   `topClearance + elementHeight + bottomConcentricMargin`
    private static func intrinsicSize(
        for content: NotchState.ContentType,
        screen: NSScreen
    ) -> (CGFloat, CGFloat) {

        switch content {

        // ── Now Playing (Landscape 3:2 Ratio Expanded Card: 2-Column Art & Controls) ──
        // Width: 354pt raw + 56pt hPadding = 410pt total width.
        // Height below cutout: 114pt (Notched screen: 114 + 32 = 146pt, visibly wide horizontal landscape card).
        // In Floating Capsule mode: 126pt (126 + 14 = 140pt).
        // When Lyrics are expanded: normalBodyHeight + 140pt lyrics drawer.
        // When Audio Route is expanded: normalBodyHeight + drawerHeight.
        case .nowPlaying:
            let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
            let baseRaw: CGFloat = 354.0
            let normalBodyHeight: CGFloat = isFloating ? 126.0 : 114.0

            if NowPlayingViewModel.shared.isLyricsExpanded {
                return (baseRaw, normalBodyHeight + 140.0)
            } else if NowPlayingViewModel.shared.isAudioRouteExpanded {
                let deviceCount = max(1, AudioDeviceManager.shared.outputDevices.count)
                let drawerHeight = min(CGFloat(deviceCount) * 38.0 + 48.0, 190.0)
                return (baseRaw, normalBodyHeight + drawerHeight)
            } else if NowPlayingViewModel.shared.isVolumeExpanded {
                return (baseRaw, normalBodyHeight + 70.0)
            } else {
                return (baseRaw, normalBodyHeight)
            }

        // ── Download (Phase 2 Faz 4: Multi-download list or Single 34×34 Badge) ──
        case .download(let primary, let all):
            let count = max(1, all.count)
            if count <= 1 {
                let nameW     = min(max(measureText(primary.filename, font: mediumFont), 130), 210)
                let subtitleStr = primary.totalBytes > 0
                    ? "\(primary.sourceFolderName) • 999.9 MB / 999.9 MB"
                    : "\(primary.sourceFolderName) • 999.9 MB"
                let subtitleW = min(measureText(subtitleStr, font: subtitleFont), 200)
                let leadingW  = max(nameW, subtitleW)
                let speedW    = measureText("128.5 MB/s", font: badgeFont)
                let percentW  = measureText("%100", font: badgeFont)
                let trailingW = max(speedW, percentW)
                let raw       = 34 + 11 + leadingW + 16 + trailingW
                return (raw, 60)
            } else if count == 2 {
                return (330, 106)
            } else if count == 3 {
                return (340, 152)
            } else {
                return (340, 168)
            }

        // ── Battery (Phase 2 Faz 1: Distinct Charging, Low+Toggle, Full+Badge Layouts) ──
        // Charging: 260pt total width (208 raw + 52 hPadding), 42pt body height.
        // Battery Low: 320pt total width (268 raw + 52 hPadding), 62pt body height (2-line + toggle).
        // Full Battery: 280pt total width (228 raw + 52 hPadding), 52pt body height (2-line + badge).
        case .batteryCharging:
            return (208, 42)

        case .batteryLow:
            return (268, 62)

        case .batteryFull:
            return (228, 52)

        // ── Bluetooth (Phase 2 Faz 3: 34×34 Badge + Status/Device Stack + 32×32 CircularBatteryView) ──
        // Height: 9pt top + 34pt badge + 9pt bottom = 52pt below cutout.
        case .bluetoothConnected(let name):
            let model = AirPodsModel(deviceName: name)
            if model.supportsFullAnimation {
                return (264, 218)
            } else {
                let actionLabel = "Bağlandı"
                let nameW   = min(measureText(name, font: titleFont), 190)
                let actionW = measureText(actionLabel, font: subtitleFont)
                let raw     = 34 + 12 + max(nameW, actionW) + 12 + 32
                return (raw, 52)
            }

        case .bluetoothDisconnected(let name):
            let actionLabel = "Bağlantı Kesildi"
            let nameW   = min(measureText(name, font: titleFont), 190)
            let actionW = measureText(actionLabel, font: subtitleFont)
            let raw     = 34 + 12 + max(nameW, actionW) + 12 + 32
            return (raw, 52)

        // ── Wi-Fi (Phase 2 Faz 5: 34×34 Badge + 2-Row Status/SSID Stack + Indicator Dot) ──
        // Height: 9pt top + 34pt badge + 9pt bottom = 52pt below cutout.
        case .wifiConnected(let ssid):
            let headerText = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "WiFi ağına bağlanıldı" : "Connected to Wi-Fi"
            let headerW = measureText(headerText, font: subtitleFont)
            let ssidW   = min(measureText(ssid.isEmpty ? "Wi-Fi Ağı" : ssid, font: titleFont), 220)
            let textW   = max(headerW, ssidW)
            let raw     = 34 + 12 + textW + 12 + 8
            return (raw, 52)

        case .wifiDisconnected:
            let headerW = measureText("Bağlantı Kesildi", font: subtitleFont)
            let subW    = measureText("Wi-Fi Kapalı", font: titleFont)
            let textW   = max(headerW, subW)
            let raw     = 34 + 12 + textW + 12 + 8
            return (raw, 52)

        // ── VPN (Phase 2 Faz 5: 34×34 Badge + 2-Row Status/Tunnel + Live Uptime Pill) ──
        // Height: 9pt top + 34pt badge + 9pt bottom = 52pt below cutout.
        case .vpnConnected(let tunnelName, _):
            let headerW = measureText("VPN Bağlandı", font: subtitleFont)
            let nameW   = min(measureText(tunnelName.isEmpty ? "Güvenli Tünel" : tunnelName, font: titleFont), 190)
            let textW   = max(headerW, nameW)
            let raw     = 34 + 12 + textW + 12 + 66
            return (raw, 52)

        // ── Focus / Do Not Disturb (34×34 Badge + Title/Subtitle) ───────────────────
        // Height: 5pt top + 34pt badge + 6pt bottom = 45pt below cutout.
        case .focusChanged(let isActive):
            let titleW = measureText("Rahatsız Etmeyin", font: mediumFont)
            let subW   = measureText(isActive ? "Odak modu etkin" : "Odak modu kapatıldı", font: subtitleFont)
            let raw    = 34 + 12 + max(titleW, subW) + 10
            return (raw, 45)

        // ── Audio Mute / Unmute (Interactive VolumeHUDView) ─────────────────────────
        // Height: 52pt below cutout (matches .volumeChange).
        case .muted(let isMuted):
            if VolumeHUDViewModel.shared.isAudioRouteExpanded {
                let deviceCount = max(2, AudioDeviceManager.shared.outputDevices.count)
                let rightPaneHeight = CGFloat(deviceCount) * 36.0 + 34.0
                let routeBodyHeight = min(max(108.0, rightPaneHeight) + 22.0, 180.0)
                return (510, routeBodyHeight)
            }
            let titleW = measureText(isMuted ? "Sessize Alındı" : "Ses Açıldı", font: mediumFont)
            let subW   = measureText(isMuted ? "Sistem sesi kapatıldı" : "Sistem sesi etkin", font: subtitleFont)
            let raw    = 34 + 12 + max(titleW, subW) + 10
            return (raw, 68)

        // ── Volume HUD (Phase 2 Faz 2: Output Device Header + Icon/Progress/Level) ──
        // Height: 68pt below cutout (2-row layout). Width dynamically adapts to device name.
        case .volumeChange(let vol):
            if VolumeHUDViewModel.shared.isAudioRouteExpanded {
                let deviceCount = max(2, AudioDeviceManager.shared.outputDevices.count)
                let rightPaneHeight = CGFloat(deviceCount) * 36.0 + 34.0
                let routeBodyHeight = min(max(108.0, rightPaneHeight) + 22.0, 180.0)
                return (510, routeBodyHeight)
            }
            let deviceName   = VolumeObserver.currentOutputDeviceName
            let headerWidth: CGFloat
            if vol <= 0.005 {
                let mutedW = measureText("Sessize Alındı", font: hudHeaderFont)
                let subW   = measureText(deviceName, font: subtitleFont)
                headerWidth = min(mutedW + 10 + subW, 250)
            } else {
                headerWidth = min(measureText(deviceName, font: hudHeaderFont), 250)
            }
            let bottomRowW: CGFloat = 22 + 10 + 140 + 10 + 28 // 210pt
            let raw = max(headerWidth + 28, bottomRowW)
            return (raw, 68)

        // ── Brightness HUD (Apple-grade screen header + icon/progress/level) ────────
        // Height: 52pt below cutout (2-row layout). Width dynamically adapts to screen name.
        case .brightnessChange:
            let rawName = NSScreen.main?.localizedName ?? "Ekran Parlaklığı"
            let screenName: String = {
                if rawName.isEmpty || rawName.lowercased().contains("built-in") {
                    return Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Ekran Parlaklığı" : "Display Brightness"
                }
                return rawName
            }()
            let headerWidth = min(measureText(screenName, font: hudHeaderFont), 250)
            let bottomRowW: CGFloat = 22 + 10 + 140 + 10 + 28 // 210pt
            let raw = max(headerWidth, bottomRowW)
            return (raw, 56)

        // ── Keyboard Brightness HUD (Apple-grade keyboard header + icon/progress/level) ──
        // Height: 56pt below cutout (2-row layout). Width adapts to localized header.
        case .keyboardBrightnessChange:
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let title = isTurkish ? "Klavye Aydınlatması" : "Keyboard Brightness"
            let headerWidth = min(measureText(title, font: hudHeaderFont), 250)
            let bottomRowW: CGFloat = 22 + 10 + 140 + 10 + 28 // 210pt
            let raw = max(headerWidth, bottomRowW)
            return (raw, 56)

        // ── Screen Recording Live Activity ──────────────────────────────────────────
        // Height: 48pt below cutout.
        case .screenRecording:
            return (308, 48)

        // ── Timer Live Activity ─────────────────────────────────────────────────────
        // Height: 80pt below cutout (12pt top margin + 56pt content + 12pt bottom margin).
        // 42x42pt tactile buttons, snug proportional side margins (26pt) and balanced middle gap.
        case .timer:
            // Fixed raw width 296pt (+ 52pt hPadding = 348pt fixed notch width)
            // Shrunk from the bottom: 64pt body height below cutout, preserving element position
            return (296, 64)

        // ── No Internet Connection System Alert ─────────────────────────────────────
        // Height: 112pt below cutout (10pt top clearance + 88pt content + 14pt bottom margin).
        // Concentric 32pt bottom radius, 14pt margins on left/right/bottom -> 18pt (36pt capsule).
        case .noInternet:
            return (352, 112)

        // ── Quick Note Composer ───────────────────────────────────────────────────
        // Height: 148pt below cutout (7pt top margin + 126pt content + 14pt concentric bottom margin).
        // Perfectly proportional, eliminating bottom excess while keeping smooth 20pt corner radius.
        case .quickNote:
            return (352, 150)

        // ── Scribble Handwriting Canvas ───────────────────────────────────────────
        // Height: 180pt below cutout (182pt floating) to give 28pt mini capsules clear breathing room.
        case .scribble:
            let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
            let bodyH: CGFloat = isFloating ? 182.0 : 180.0
            return (410, bodyH)

        // ── Quick Note Saved HUD ──────────────────────────────────────────────────
        // Height: 52pt below cutout (standard system HUD).
        case .quickNoteSaved(let title):
            let titleW = measureText(title.isEmpty ? "Yeni Not" : title, font: titleFont)
            let raw = max(260.0, min(titleW + 120.0, 360.0))
            return (raw, 52)

        // ── Quick Reminder Composer ───────────────────────────────────────────────
        // Height: 136pt below cutout (7pt top margin + 116pt content + 13pt concentric bottom margin).
        case .quickReminder:
            return (416, 136)

        // ── Quick Reminder Saved HUD ──────────────────────────────────────────────
        // Height: 52pt below cutout (standard system HUD).
        case .quickReminderSaved(let title):
            let titleW = measureText(title.isEmpty ? "Yeni Anımsatıcı" : title, font: titleFont)
            let raw = max(260.0, min(titleW + 120.0, 360.0))
            return (raw, 52)

        // ── Shortcuts Live Activity & Completion HUD ──────────────────────────────
        case .shortcutRunning(let item):
            let titleW = measureText(item.name, font: titleFont)
            let raw = max(296.0, min(titleW + 168.0, 380.0))
            return (raw, 52)

        case .shortcutCompleted(let item):
            let titleW = measureText(item.name, font: titleFont)
            if let output = item.trimmedOutput {
                let outW = measureText(String(output.prefix(52)), font: subtitleFont)
                let raw = max(336.0, min(max(titleW + 178.0, outW + 96.0), 424.0))
                return (raw, 84)
            }
            let raw = max(260.0, min(titleW + 124.0, 360.0))
            return (raw, 52)

        // ── Accessibility Permission Action Card ─────────────────────────────────
        // Height: 180pt below cutout. Symmetrical squarish Apple card (~1.25:1 aspect ratio)
        // with concentric 26pt corners and snug, balanced 16pt bottom margin.
        case .accessibilityPermissionRequired:
            return (276, 184)

        // ── Spotify Authorized Success Checkmark HUD ──────────────────────────────
        // Height: 86pt below cutout. Symmetrical Apple-grade animated vector checkmark HUD,
        // perfectly centered with proportional 24pt vertical margins concentric with bottom curvature.
        case .spotifyAuthorized:
            return (220, 86)

        // ── Quick Action Menu (2-Finger Swipe Gesture) ───────────────────────────
        // Dimensions dynamically derived via QuickActionMenuGeometryEngine based on
        // item count, icon size, corner curvature, and safe tangent margins.
        case .emptySquareMenu:
            let metrics = QuickActionMenuGeometryEngine.calculate(screen: screen)
            let bodyH = NotchPositionCalculator.isFloatingCapsule(for: screen) ? metrics.floatingBodyHeight : metrics.totalBodyHeight
            return (metrics.totalBodyWidth, bodyH)

        // ── Camera Mirror Modal (Live Face / Hair Video Check) ─────────────────────
        // Height: 320pt below cutout (324pt floating). 468pt width on notched Mac (440pt floating). Symmetrical concentric Apple mirror viewfinder.
        case .cameraMirror:
            let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
            let width: CGFloat = isFloating ? 440.0 : 468.0
            let bodyH: CGFloat = isFloating ? 324.0 : 320.0
            return (width, bodyH)

        // ── Timer Setup Modal ──────────────────────────────────────────────────────
        // Height: 72pt below cutout (9pt top margin + 54pt content + 9pt bottom margin).
        // Symmetrical Apple Dynamic Notch Timer interface, identical in height and width to Timer Live Activity.
        case .timerSetup:
            return (296, 72)

        // ── Clipboard History Manager (Proportional Spotlight Modal + Concentric Selector Rail) ──
        // Fixed 428pt inner width (488pt notched / 460pt floating), 32pt concentric bottom corners.
        case .clipboard(let items):
            let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
            let internalH: CGFloat
            if items.isEmpty {
                internalH = 148.0
            } else if items.count == 1 {
                internalH = 156.0
            } else {
                internalH = 196.0
            }
            let bodyH: CGFloat = isFloating ? (internalH + 18.0) : (internalH + 26.0)
            return (428.0, bodyH)

        // ── Screenshot Capture Alert (AirPods-style Vertical Layout) ──────────────
        // Height: ~238pt below cutout (header + 114pt hero stage + circular action dock + proportional bottom margin)
        // Width: 244pt raw width (AirPods-grade balanced proportion)
        case .screenshot:
            return (244, 238)

        // ── Temporary File Shelf / Tray (Phase 3 Drag & Drop) ──────────────────────
        // Height: 106pt below cutout when empty (providing concentric 16pt+ bottom margin),
        //         138pt below cutout when populated with item cards.
        case .shelf:
            let itemCount = ShelfManager.shared.items.count
            if itemCount == 0 {
                return (356, 106)
            } else if itemCount == 1 {
                return (356, 138)
            } else if itemCount == 2 {
                return (380, 138)
            } else {
                return (410, 138)
            }

        // ── External Drive (USB / SSD / SD / DMG Live Activity & Card) ──────────────
        // Height: Header + rows + bottom margin. Single drive = 86pt, dual = 144pt.
        case .externalDrive(let drives):
            let count = max(1, drives.count)
            let rowHeight: CGFloat = 56.0
            let headerHeight: CGFloat = 24.0
            let bodyHeight = min(CGFloat(count) * rowHeight + headerHeight + 22.0, 240.0)
            let rawWidth: CGFloat = count > 1 ? 380.0 : 360.0
            return (rawWidth, bodyHeight)

        // ── External Drive Ejected Alert ───────────────────────────────────────────
        case .externalDriveEjected(let name, _):
            let titleW = measureText("Güvenle Çıkarıldı", font: mediumFont)
            let subW   = measureText("\(name) artık çıkarılabilir", font: subtitleFont)
            let raw    = 34 + 12 + max(titleW, subW) + 12 + 24
            return (raw, 52)

        // ── Calendar Event (Live Activity Card) ────────────────────────────────────
        case .calendarEvent(let event):
            if event.isPlaceholder {
                let titleW = measureText(event.title, font: titleFont)
                let noteW = measureText(event.notes ?? "", font: subtitleFont) + 28.0
                let rawWidth = max(348.0, min(max(titleW, noteW) + 56.0, 396.0))
                return (rawWidth, 144.0)
            }
            let hasNext = (CalendarManager.shared.nextItem(after: event) != nil)
            let bodyHeight: CGFloat = hasNext ? 182.0 : 144.0
            let titleW = measureText(event.title, font: titleFont)
            let headerW = measureText(event.calendarTitle, font: subtitleFont) + measureText(event.statusBadgeText, font: calendarBadgeFont) + 48.0
            let rawWidth = max(348.0, min(max(titleW + 84.0, headerW), 396.0))
            return (rawWidth, bodyHeight)

        // ── Calendar Event Alert (Transient HUD) ───────────────────────────────────
        case .calendarAlert(let event):
            let titleW = measureText(event.title, font: titleFont)
            let raw = max(330.0, min(titleW + 172.0, 412.0))
            return (raw, 56)

        // ── Personal Hotspot Live Activity Card ────────────────────────────────────
        // Height: 158pt below cutout (10pt top + 134pt content + 14pt bottom).
        // Concentric 32pt bottom radius, 14pt margins on sides/bottom -> 18pt (36pt capsule).
        case .hotspot(let hotspot):
            let nameW = measureText(hotspot.deviceName, font: mediumFont)
            let rawWidth = max(356.0, min(nameW + 190.0, 412.0))
            return (rawWidth, 158)

        // ── Personal Hotspot Low Battery Alert (Transient HUD) ────────────────────
        case .hotspotLowBattery(let hotspot):
            let nameW = measureText(hotspot.deviceName, font: mediumFont)
            let raw = max(320.0, min(nameW + 150.0, 400.0))
            return (raw, 56)

        // ── Onboarding Presentation (First Launch & Welcome Experience) ──────────
        case .onboarding(let step):
            let isNotchless = !NotchDetector.hasPhysicalNotch(on: screen)
            let size = step.dynamicSize(baseWidth: 160, isNotchless: isNotchless)
            return (size.width, size.height)

        case .welcomeGreeting:
            let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
            let baseWidth = isFloating ? 140.0 : NotchPositionCalculator.notchBaseWidth(for: screen)
            let w = isFloating ? 320.0 : max(baseWidth + 140.0, 360.0)
            return (w, 116.0)
        }
    }

    // MARK: - Text Measurement Helper

    static func measureText(_ text: String, font: NSFont) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        return ceil((text as NSString).size(withAttributes: attrs).width)
    }
}
