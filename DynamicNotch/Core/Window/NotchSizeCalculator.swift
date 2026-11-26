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

    private static let titleFont    = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let mediumFont   = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    private static let subtitleFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    private static let badgeFont    = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .bold)

    // MARK: - Public API

    static func dynamicSize(
        for content: NotchState.ContentType,
        screen: NSScreen = NSScreen.main ?? NSScreen.screens[0]
    ) -> CGSize {
        let isFloating      = NotchPositionCalculator.isFloatingCapsule(for: screen)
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
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 360.0)
        } else if case .calendarAlert = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 330.0)
        } else if case .hotspot = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 360.0)
        } else if case .hotspotLowBattery = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 330.0)
        } else if case .noInternet = content {
            hPadding = 54.0
            minWidth = max(baseNotchWidth + 50.0, 320.0)
        } else if case .quickNote = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 380.0)
        } else if case .quickNoteSaved = content {
            hPadding = 52.0
            minWidth = max(baseNotchWidth + 50.0, 300.0)
        } else if case .quickReminder = content {
            hPadding = 48.0
            minWidth = max(baseNotchWidth + 60.0, 380.0)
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
            minWidth = max(baseNotchWidth + 60.0, 380.0)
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

    /// Expanded size when the user hovers over the notch while no active alert/media is playing.
    static func standbyExpandedSize(
        screen: NSScreen = NSScreen.main ?? NSScreen.screens[0]
    ) -> CGSize {
        let isFloating      = NotchPositionCalculator.isFloatingCapsule(for: screen)
        let compactWidth    = NotchPositionCalculator.idleFrame(for: screen).width
        let topCutoutHeight = isFloating ? 14.0 : NotchPositionCalculator.effectiveNotchHeight(for: screen)
        let targetWidth     = max(compactWidth + 60.0, 356.0)
        return CGSize(
            width: ceil(targetWidth),
            height: ceil(66.0 + topCutoutHeight)
        )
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
            let deviceFont   = NSFont.systemFont(ofSize: 12, weight: .medium)
            let deviceName   = VolumeObserver.currentOutputDeviceName
            let headerWidth: CGFloat
            if vol <= 0.005 {
                let mutedW = measureText("Sessize Alındı", font: deviceFont)
                let subW   = measureText(deviceName, font: subtitleFont)
                headerWidth = min(mutedW + 10 + subW, 250)
            } else {
                headerWidth = min(measureText(deviceName, font: deviceFont), 250)
            }
            let bottomRowW: CGFloat = 22 + 10 + 140 + 10 + 28 // 210pt
            let raw = max(headerWidth + 28, bottomRowW)
            return (raw, 68)

        // ── Brightness HUD (Apple-grade screen header + icon/progress/level) ────────
        // Height: 52pt below cutout (2-row layout). Width dynamically adapts to screen name.
        case .brightnessChange:
            let screenFont = NSFont.systemFont(ofSize: 12, weight: .medium)
            let rawName = NSScreen.main?.localizedName ?? "Ekran Parlaklığı"
            let screenName: String = {
                if rawName.isEmpty || rawName.lowercased().contains("built-in") {
                    return Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true ? "Ekran Parlaklığı" : "Display Brightness"
                }
                return rawName
            }()
            let headerWidth = min(measureText(screenName, font: screenFont), 250)
            let bottomRowW: CGFloat = 22 + 10 + 140 + 10 + 28 // 210pt
            let raw = max(headerWidth, bottomRowW)
            return (raw, 56)

        // ── Keyboard Brightness HUD (Apple-grade keyboard header + icon/progress/level) ──
        // Height: 56pt below cutout (2-row layout). Width adapts to localized header.
        case .keyboardBrightnessChange:
            let titleFont = NSFont.systemFont(ofSize: 12, weight: .medium)
            let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
            let title = isTurkish ? "Klavye Aydınlatması" : "Keyboard Brightness"
            let headerWidth = min(measureText(title, font: titleFont), 250)
            let bottomRowW: CGFloat = 22 + 10 + 140 + 10 + 28 // 210pt
            let raw = max(headerWidth, bottomRowW)
            return (raw, 56)

        // ── Screen Recording Live Activity ──────────────────────────────────────────
        // Height: 48pt below cutout.
        case .screenRecording:
            return (280, 48)

        // ── Timer Live Activity ─────────────────────────────────────────────────────
        // Height: 80pt below cutout (12pt top margin + 56pt content + 12pt bottom margin).
        // 42x42pt tactile buttons, snug proportional side margins (26pt) and balanced middle gap.
        case .timer:
            // Fixed raw width 296pt (+ 52pt hPadding = 348pt fixed notch width)
            // Shrunk from the bottom: 64pt body height below cutout, preserving element position
            return (296, 64)

        // ── No Internet Connection System Alert ─────────────────────────────────────
        // Height: 72pt below cutout. Symmetrical 3-column layout with stacked action buttons on right.
        // Proportional margins: 15pt wall side distance, 15pt bottom margin, 7pt top clearance.
        // Body height = 7pt top + 50pt content + 15pt bottom = 72pt.
        case .noInternet:
            return (320, 72)

        // ── Quick Note Composer ───────────────────────────────────────────────────
        // Height: 148pt below cutout (7pt top margin + 126pt content + 14pt concentric bottom margin).
        // Perfectly proportional, eliminating bottom excess while keeping smooth 20pt corner radius.
        case .quickNote:
            return (352, 148)

        // ── Scribble Handwriting Canvas ───────────────────────────────────────────
        // Height: 176pt below cutout (6pt top clearance + 155pt content + 15pt bottom margin).
        // Concentric equidistant margins: exactly 15pt to side borders and 15pt to bottom border.
        case .scribble:
            let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
            let bodyH: CGFloat = isFloating ? 180.0 : 176.0
            return (350, bodyH)

        // ── Quick Note Saved HUD ──────────────────────────────────────────────────
        // Height: 52pt below cutout (standard system HUD).
        case .quickNoteSaved(let title):
            let titleW = measureText(title.isEmpty ? "Yeni Not" : title, font: titleFont)
            let raw = max(260.0, min(titleW + 120.0, 360.0))
            return (raw, 52)

        // ── Quick Reminder Composer ───────────────────────────────────────────────
        // Height: 132pt below cutout (7pt top margin + 112pt content + 13pt concentric bottom margin).
        // Perfectly proportional, eliminating bottom excess while keeping smooth 20pt corner radius.
        case .quickReminder:
            return (368, 132)

        // ── Quick Reminder Saved HUD ──────────────────────────────────────────────
        // Height: 52pt below cutout (standard system HUD).
        case .quickReminderSaved(let title):
            let titleW = measureText(title.isEmpty ? "Yeni Anımsatıcı" : title, font: titleFont)
            let raw = max(260.0, min(titleW + 120.0, 360.0))
            return (raw, 52)

        // ── Shortcuts Live Activity & Completion HUD ──────────────────────────────
        case .shortcutRunning(let item):
            let titleW = measureText(item.name, font: titleFont)
            let raw = max(276.0, min(titleW + 148.0, 360.0))
            return (raw, 52)

        case .shortcutCompleted(let item):
            let titleW = measureText(item.name, font: titleFont)
            if let output = item.trimmedOutput {
                let outW = measureText(String(output.prefix(52)), font: subtitleFont)
                let raw = max(316.0, min(max(titleW + 170.0, outW + 64.0), 400.0))
                return (raw, 84)
            }
            let raw = max(260.0, min(titleW + 124.0, 360.0))
            return (raw, 52)

        // ── Accessibility Permission Action Card ─────────────────────────────────
        // Height: 180pt below cutout. Symmetrical squarish Apple card (~1.25:1 aspect ratio)
        // with concentric 26pt corners and snug, balanced 16pt bottom margin.
        case .accessibilityPermissionRequired:
            return (276, 180)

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
            let headerHeight: CGFloat = 22.0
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
                let rawWidth = max(372.0, min(max(titleW, noteW) + 56.0, 440.0))
                return (rawWidth, 124.0)
            }
            let hasNext = (CalendarManager.shared.nextItem(after: event) != nil)
            let bodyHeight: CGFloat = hasNext ? 146.0 : 122.0
            let titleW = measureText(event.title, font: titleFont)
            let badgeFont = NSFont.systemFont(ofSize: 11, weight: .bold)
            let headerW = measureText(event.calendarTitle, font: subtitleFont) + measureText(event.statusBadgeText, font: badgeFont) + 48.0
            let rawWidth = max(360.0, min(max(titleW + 90.0, headerW), 440.0))
            return (rawWidth, bodyHeight)

        // ── Calendar Event Alert (Transient HUD) ───────────────────────────────────
        case .calendarAlert(let event):
            let titleW = measureText(event.title, font: titleFont)
            let raw = max(310.0, min(titleW + 150.0, 390.0))
            return (raw, 56)

        // ── Personal Hotspot Live Activity Card ────────────────────────────────────
        case .hotspot(let hotspot):
            let nameW = measureText(hotspot.deviceName, font: mediumFont)
            let rawWidth = max(360.0, min(nameW + 170.0, 430.0))
            return (rawWidth, 142)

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

// MARK: - Quick Action Menu / iOS 26 Control Center Geometry Engine (Concentric Dynamic Bounds)

@MainActor
struct QuickActionMenuMetrics {
    let cellSize: CGFloat
    let gridSpacing: CGFloat
    let columnCount: Int
    let rowCount: Int
    let gridWidth: CGFloat
    let gridViewportWidth: CGFloat
    let needsHorizontalScroll: Bool
    let gridContentHeight: CGFloat
    let gridViewportHeight: CGFloat
    let needsVerticalScroll: Bool
    let horizontalInnerPadding: CGFloat
    let headerAreaHeight: CGFloat
    let bottomInnerPadding: CGFloat
    let outerBottomCornerRadius: CGFloat
    let boxSize: CGFloat // Legacy alias for spaces subpanel width/height
    let bodyWidth: CGFloat
    let horizontalPadding: CGFloat
    let topCutoutHeight: CGFloat
    let usesNotchLevelToolbar: Bool
    let topClearanceBelowCutout: CGFloat
    let floatingTopPadding: CGFloat
    let bottomPadding: CGFloat
    let totalBodyWidth: CGFloat
    let totalBodyHeight: CGFloat
    let floatingBodyHeight: CGFloat

    var totalPanelHeight: CGFloat {
        topCutoutHeight + totalBodyHeight
    }
}

@MainActor
struct QuickActionMenuGeometryEngine {

    /// iOS 26 1x1 cell dimension (56 x 56 pt) & 10pt grid spacing.
    static let standardCellSize: CGFloat = 56.0
    static let gridSpacing: CGFloat = 10.0
    static let baseColumnCount: Int = 6
    static let minimumGridWidth: CGFloat = CGFloat(baseColumnCount) * standardCellSize + CGFloat(baseColumnCount - 1) * gridSpacing // 386.0 pt
    static let innerSideMargin: CGFloat = 16.0
    static let outerBottomCornerRadius: CGFloat = 40.0 // 24pt (2x2 corner) + 16pt inset = exact concentricity

    /// Standard Apple Control Center squircle icon dimension (kept for catalog compatibility)
    static let standardIconSize: CGFloat = 46.0

    /// Computes full dynamic geometry, margins, and proportional spacing using the active target screen.
    static func calculate(
        itemCount: Int = 8,
        pageCount: Int = 1
    ) -> QuickActionMenuMetrics {
        calculate(screen: ScreenHelper.targetScreen, itemCount: itemCount, pageCount: pageCount)
    }

    /// Computes full dynamic geometry, margins, and proportional spacing for an explicit screen.
    static func calculate(
        screen: NSScreen,
        itemCount: Int = 8,
        pageCount: Int = 1
    ) -> QuickActionMenuMetrics {
        let isFloating = NotchPositionCalculator.isFloatingCapsule(for: screen)
        let manager = ControlCenterManager.shared
        let viewModel = NotchViewModel.shared
        let isShowingSpaces = viewModel?.isShowingSpacesSubpanel ?? false
        let isShowingCatalog = manager.isCatalogPresented
        let isEditMode = manager.isEditMode

        let topEarRadius: CGFloat = 14.0
        let topCutoutHeight: CGFloat = isFloating ? 0.0 : NotchPositionCalculator.effectiveNotchHeight(for: screen)
        let usesNotchLevelToolbar: Bool = !isFloating && !isEditMode && !isShowingCatalog && !isShowingSpaces
        let topClearanceBelowCutout: CGFloat = isFloating ? 12.0 : (usesNotchLevelToolbar ? 6.0 : 8.0)
        let headerBarHeight: CGFloat = usesNotchLevelToolbar ? 0.0 : (isEditMode ? 32.0 : 26.0)
        let headerBottomSpacing: CGFloat = usesNotchLevelToolbar ? 0.0 : 6.0
        let headerAreaHeight: CGFloat = topClearanceBelowCutout + headerBarHeight + headerBottomSpacing
        let bottomInnerPadding: CGFloat = innerSideMargin // 16.0 pt

        let cols = max(ControlGridLayoutEngine.minimumColumnCount, manager.occupiedColumnCount)
        let rows = max(1, manager.occupiedRowCount)

        let rawGridWidth = CGFloat(cols) * standardCellSize + CGFloat(max(0, cols - 1)) * gridSpacing
        let rawGridHeight = CGFloat(rows) * standardCellSize + CGFloat(max(0, rows - 1)) * gridSpacing

        let canvasWidth = NotchPositionCalculator.fixedCanvasFrame(for: screen).width
        let maxPanelWidthFromScreen = min(screen.visibleFrame.width * 0.68, canvasWidth - 24.0)
        let chromeHorizontalOverhead = (isFloating ? 0.0 : (topEarRadius * 2.0)) + (innerSideMargin * 2.0)
        let maxGridViewportWidth = max(minimumGridWidth, floor(maxPanelWidthFromScreen - chromeHorizontalOverhead))

        let cutoutHeight = isFloating ? NotchPositionCalculator.floatingTopOffset(for: screen) : NotchPositionCalculator.effectiveNotchHeight(for: screen)
        let maxTotalHeightFromScreen = min(max(screen.visibleFrame.height * 0.56, 390.0), 540.0)
        let maxGridViewportHeight = max(220.0, floor(maxTotalHeightFromScreen - cutoutHeight - headerAreaHeight - bottomInnerPadding))

        let gridViewportWidth: CGFloat
        let needsHorizontalScroll: Bool
        let gridViewportHeight: CGFloat
        let needsVerticalScroll: Bool
        let bodyWidth: CGFloat
        let totalBodyHeight: CGFloat

        if isShowingSpaces {
            let spacesGridW: CGFloat = 254.0
            gridViewportWidth = spacesGridW
            needsHorizontalScroll = false
            gridViewportHeight = 220.0
            needsVerticalScroll = false
            bodyWidth = spacesGridW + (innerSideMargin * 2.0)
            totalBodyHeight = 304.0
        } else if isShowingCatalog {
            let catalogBodyW = max(440.0, min(520.0, maxGridViewportWidth + (innerSideMargin * 2.0)))
            let catalogBodyH = min(386.0, max(320.0, floor(maxTotalHeightFromScreen - cutoutHeight)))
            gridViewportWidth = catalogBodyW - (innerSideMargin * 2.0)
            needsHorizontalScroll = false
            gridViewportHeight = max(240.0, catalogBodyH - headerAreaHeight - bottomInnerPadding)
            needsVerticalScroll = false
            bodyWidth = catalogBodyW
            totalBodyHeight = catalogBodyH
        } else {
            needsHorizontalScroll = rawGridWidth > (maxGridViewportWidth + 1.0)
            gridViewportWidth = min(rawGridWidth, maxGridViewportWidth)
            needsVerticalScroll = rawGridHeight > (maxGridViewportHeight + 1.0)
            gridViewportHeight = min(rawGridHeight, maxGridViewportHeight)
            bodyWidth = gridViewportWidth + (innerSideMargin * 2.0)
            totalBodyHeight = headerAreaHeight + gridViewportHeight + bottomInnerPadding
        }

        let totalWidth: CGFloat = isFloating ? bodyWidth : (bodyWidth + (topEarRadius * 2.0))

        return QuickActionMenuMetrics(
            cellSize: standardCellSize,
            gridSpacing: gridSpacing,
            columnCount: cols,
            rowCount: rows,
            gridWidth: rawGridWidth,
            gridViewportWidth: gridViewportWidth,
            needsHorizontalScroll: needsHorizontalScroll,
            gridContentHeight: rawGridHeight,
            gridViewportHeight: gridViewportHeight,
            needsVerticalScroll: needsVerticalScroll,
            horizontalInnerPadding: innerSideMargin,
            headerAreaHeight: headerAreaHeight,
            bottomInnerPadding: bottomInnerPadding,
            outerBottomCornerRadius: outerBottomCornerRadius,
            boxSize: bodyWidth,
            bodyWidth: bodyWidth,
            horizontalPadding: isFloating ? 0.0 : topEarRadius,
            topCutoutHeight: topCutoutHeight,
            usesNotchLevelToolbar: usesNotchLevelToolbar,
            topClearanceBelowCutout: topClearanceBelowCutout,
            floatingTopPadding: 0.0,
            bottomPadding: bottomInnerPadding,
            totalBodyWidth: totalWidth,
            totalBodyHeight: totalBodyHeight,
            floatingBodyHeight: totalBodyHeight
        )
    }
}
