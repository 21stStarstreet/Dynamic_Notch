//
//  ControlCenterModels.swift
//  DynamicNotch
//
//  iOS 26 / macOS 26 Tahoe Liquid Glass Control Center Data Models.
//

import SwiftUI

// MARK: - Grid Span Sizes

enum ControlGridSize: String, CaseIterable, Identifiable, Codable, Hashable {
    case w1h1 = "1x1"
    case w2h1 = "2x1"
    case w3h1 = "3x1"
    case w4h1 = "4x1"
    case w1h2 = "1x2"
    case w2h2 = "2x2"
    case w3h2 = "3x2"
    case w4h2 = "4x2"

    var id: String { rawValue }

    var colSpan: Int {
        switch self {
        case .w1h1, .w1h2: return 1
        case .w2h1, .w2h2: return 2
        case .w3h1, .w3h2: return 3
        case .w4h1, .w4h2: return 4
        }
    }

    var rowSpan: Int {
        switch self {
        case .w1h1, .w2h1, .w3h1, .w4h1: return 1
        case .w1h2, .w2h2, .w3h2, .w4h2: return 2
        }
    }

    var displayLabel: String {
        switch self {
        case .w1h1: return "1×1"
        case .w2h1: return "2×1"
        case .w3h1: return "3×1"
        case .w4h1: return "4×1"
        case .w1h2: return "1×2"
        case .w2h2: return "2×2"
        case .w3h2: return "3×2"
        case .w4h2: return "4×2"
        }
    }

    var friendlyLabel: String {
        switch self {
        case .w1h1: return "Küçük (1×1)"
        case .w2h1: return "Yatay (2×1)"
        case .w3h1: return "Geniş (3×1)"
        case .w4h1: return "Tam Geniş (4×1)"
        case .w1h2: return "Dikey (1×2)"
        case .w2h2: return "Kare (2×2)"
        case .w3h2: return "Büyük (3×2)"
        case .w4h2: return "Geniş Kart (4×2)"
        }
    }

    init?(colSpan: Int, rowSpan: Int) {
        switch (colSpan, rowSpan) {
        case (1, 1): self = .w1h1
        case (2, 1): self = .w2h1
        case (3, 1): self = .w3h1
        case (4, 1): self = .w4h1
        case (1, 2): self = .w1h2
        case (2, 2): self = .w2h2
        case (3, 2): self = .w3h2
        case (4, 2): self = .w4h2
        default:     return nil
        }
    }

    func pixelSize(cellSize: CGFloat, spacing: CGFloat) -> CGSize {
        let w = CGFloat(colSpan) * cellSize + CGFloat(max(0, colSpan - 1)) * spacing
        let h = CGFloat(rowSpan) * cellSize + CGFloat(max(0, rowSpan - 1)) * spacing
        return CGSize(width: w, height: h)
    }

    func cornerRadius(cellSize: CGFloat) -> CGFloat {
        switch self {
        case .w1h1, .w2h1, .w3h1, .w4h1, .w1h2:
            return cellSize / 2.0
        case .w2h2, .w3h2, .w4h2:
            return 24.0
        }
    }

    var connectivityClusterMaxItems: Int {
        max(1, colSpan * rowSpan)
    }

    var shortcutMaxItems: Int {
        switch self {
        case .w1h1, .w2h1, .w1h2:
            return 1
        case .w3h1:
            return 2
        case .w4h1:
            return 3
        case .w2h2:
            return 4
        case .w3h2, .w4h2:
            return 6
        }
    }
}

// MARK: - Customizable Connectivity Cluster Controls

enum ConnectivityControlKind: String, CaseIterable, Identifiable, Codable, Hashable {
    case wifi
    case hotspot
    case bluetooth
    case focus
    case vpn
    case sound
    case mute
    case lockScreen
    case eject
    case mirror
    case spaces
    case timer
    case clipboard
    case notes
    case reminders
    case screenshotOCR
    case calendar
    case scribble

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wifi:          return "Wi-Fi"
        case .hotspot:       return "Hotspot"
        case .bluetooth:     return "Bluetooth"
        case .focus:         return "Odak"
        case .vpn:           return "VPN"
        case .sound:         return "Ses Çıkışı"
        case .mute:          return "Sessiz"
        case .lockScreen:    return "Kilitle"
        case .eject:         return "Disk Çıkar"
        case .mirror:        return "Ayna"
        case .spaces:        return "Masaüstüler"
        case .timer:         return "Zamanlayıcı"
        case .clipboard:     return "Pano"
        case .notes:         return "Notlar"
        case .reminders:     return "Anımsatıcı"
        case .screenshotOCR: return "OCR"
        case .calendar:      return "Takvim"
        case .scribble:      return "Scribble"
        }
    }

    var systemImage: String {
        switch self {
        case .wifi:          return "wifi"
        case .hotspot:       return "personalhotspot"
        case .bluetooth:     return "dot.radiowaves.left.and.right"
        case .focus:         return "moon.fill"
        case .vpn:           return "lock.shield.fill"
        case .sound:         return "airpodspro"
        case .mute:          return "speaker.slash.fill"
        case .lockScreen:    return "lock.fill"
        case .eject:         return "eject.fill"
        case .mirror:        return "web.camera.fill"
        case .spaces:        return "squares.leading.rectangle"
        case .timer:         return "timer"
        case .clipboard:     return "doc.on.clipboard.fill"
        case .notes:         return "note.text"
        case .reminders:     return "checklist"
        case .screenshotOCR: return "text.viewfinder"
        case .calendar:      return "calendar"
        case .scribble:      return "applepencil.and.scribble"
        }
    }

    var accentColor: Color {
        if let moduleKind = correspondingModuleKind {
            return moduleKind.accentColor
        }
        switch self {
        case .wifi:      return Color(red: 0.04, green: 0.52, blue: 1.00)
        case .hotspot:   return Color(red: 0.19, green: 0.82, blue: 0.35)
        case .bluetooth: return Color(red: 0.04, green: 0.52, blue: 1.00)
        case .vpn:       return Color(red: 0.37, green: 0.36, blue: 0.90)
        default:         return Color(red: 0.04, green: 0.52, blue: 1.00)
        }
    }

    var correspondingModuleKind: ControlModuleKind? {
        switch self {
        case .focus:         return .focus
        case .sound:         return .sound
        case .mute:          return .mute
        case .lockScreen:    return .lockScreen
        case .eject:         return .eject
        case .mirror:        return .mirror
        case .spaces:        return .spaces
        case .timer:         return .timer
        case .clipboard:     return .clipboard
        case .notes:         return .notes
        case .reminders:     return .reminders
        case .screenshotOCR: return .screenshotOCR
        case .calendar:      return .calendar
        case .scribble:      return .scribble
        case .wifi, .hotspot, .bluetooth, .vpn:
            return nil
        }
    }

    static let defaultSequence: [ConnectivityControlKind] = [
        .wifi, .hotspot, .bluetooth, .focus, .vpn, .sound, .mute, .lockScreen
    ]

    static func defaultItems(for size: ControlGridSize) -> [ConnectivityControlKind] {
        switch size {
        case .w2h1:
            return [.wifi, .bluetooth]
        case .w3h1:
            return [.wifi, .bluetooth, .focus]
        default:
            return Array(defaultSequence.prefix(size.connectivityClusterMaxItems))
        }
    }

    static func normalized(_ raw: [ConnectivityControlKind], for size: ControlGridSize) -> [ConnectivityControlKind] {
        let maxCount = size.connectivityClusterMaxItems
        var seen = Set<ConnectivityControlKind>()
        var result: [ConnectivityControlKind] = []
        for item in raw where seen.insert(item).inserted {
            result.append(item)
            if result.count == maxCount {
                break
            }
        }
        return result.isEmpty ? defaultItems(for: size) : result
    }
}

// MARK: - Catalog Categories

enum ControlCenterCategory: String, CaseIterable, Identifiable {
    case systemLive   = "Sistem & Canlı"
    case connectivity = "Bağlantı & Kontrol"
    case productivity = "Üretkenlik"
    case utilities    = "Araçlar"

    var id: String { rawValue }

    var sidebarTitle: String {
        switch self {
        case .systemLive:   return "Sistem"
        case .connectivity: return "Bağlantı"
        case .productivity: return "Üretkenlik"
        case .utilities:    return "Araçlar"
        }
    }

    var systemImage: String {
        switch self {
        case .systemLive:   return "slider.horizontal.3"
        case .connectivity: return "wifi"
        case .productivity: return "square.and.pencil"
        case .utilities:    return "wrench.and.screwdriver"
        }
    }
}

// MARK: - Module Kinds

enum ControlModuleKind: String, CaseIterable, Identifiable, Codable, Hashable {
    // Rich iOS 26 System Widgets & Sliders
    case mediaPlayer
    case connectivityCluster
    case volumeSlider
    case brightnessSlider
    case keyboardBrightnessSlider
    case batteryStatus
    case appearance
    case downloads

    // Quick Action Utilities (1-to-1 compatible with QuickActionType)
    case focus
    case timer
    case spaces
    case clipboard
    case notes
    case reminders
    case sound
    case eject
    case mirror
    case screenshotOCR
    case shelf
    case calendar
    case lockScreen
    case mute
    case scribble
    case keepAwake
    case micMute
    case shortcuts

    var id: String { rawValue }

    var title: String {
        if let action = quickActionType {
            return action.title
        }
        switch self {
        case .mediaPlayer:              return "Medya Oynatıcı"
        case .connectivityCluster:      return "Bağlantı Kümesi"
        case .volumeSlider:             return "Ses Düzeyi"
        case .brightnessSlider:         return "Ekran Parlaklığı"
        case .keyboardBrightnessSlider: return "Klavye Işığı"
        case .batteryStatus:            return "Pil Durumu"
        case .keepAwake:                return "Uyanık Tut"
        case .micMute:                  return "Mikrofon"
        case .appearance:               return "Görünüm"
        case .downloads:                return "İndirmeler"
        case .shortcuts:                return "Kestirmeler"
        default:                        return rawValue
        }
    }

    var subtitle: String {
        if let action = quickActionType {
            return action.helpText
        }
        switch self {
        case .mediaPlayer:              return "Şimdi Çalan & Kontroller"
        case .connectivityCluster:      return "Wi-Fi, Hotspot, Bluetooth & Odak"
        case .volumeSlider:             return "Canlı Ses Kaydırıcısı"
        case .brightnessSlider:         return "Ekran Parlaklığı Kaydırıcısı"
        case .keyboardBrightnessSlider: return "Klavye Aydınlatması"
        case .batteryStatus:            return "Anlık Şarj & Güç Durumu"
        case .keepAwake:                return "Ekran ve Uyku Engelle"
        case .micMute:                  return "Sistem Mikrofonunu Sustur"
        case .appearance:               return "Koyu Mod & Night Shift"
        case .downloads:                return "Canlı İndirme Takibi"
        case .shortcuts:                return "macOS Kestirmelerini Çalıştır"
        default:                        return ""
        }
    }

    var systemImage: String {
        switch self {
        case .mediaPlayer:              return "music.note"
        case .connectivityCluster:      return "antenna.radiowaves.left.and.right"
        case .volumeSlider:             return "speaker.wave.3.fill"
        case .brightnessSlider:         return "sun.max.fill"
        case .keyboardBrightnessSlider: return "light.max"
        case .batteryStatus:            return "battery.100"
        case .appearance:               return "circle.lefthalf.filled"
        case .downloads:                return "arrow.down.circle.fill"
        case .focus:                    return "moon.fill"
        case .timer:                    return "timer"
        case .spaces:                   return "squares.leading.rectangle"
        case .clipboard:                return "doc.on.clipboard.fill"
        case .notes:                    return "note.text"
        case .reminders:                return "checklist"
        case .sound:                    return "airpodspro"
        case .eject:                    return "eject.fill"
        case .mirror:                   return "web.camera.fill"
        case .screenshotOCR:            return "text.viewfinder"
        case .shelf:                    return "tray.full.fill"
        case .calendar:                 return "calendar"
        case .lockScreen:               return "lock.fill"
        case .mute:                     return "speaker.slash.fill"
        case .scribble:                 return "applepencil.and.scribble"
        case .keepAwake:                return "cup.and.saucer.fill"
        case .micMute:                  return "mic.fill"
        case .shortcuts:                return "square.stack.3d.up.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .mediaPlayer:              return Color(red: 1.00, green: 0.18, blue: 0.33)
        case .connectivityCluster:      return Color(red: 0.00, green: 0.48, blue: 1.00)
        case .volumeSlider:             return Color(red: 0.00, green: 0.48, blue: 1.00)
        case .brightnessSlider:         return Color(red: 1.00, green: 0.75, blue: 0.00)
        case .keyboardBrightnessSlider: return Color(red: 0.20, green: 0.68, blue: 0.90)
        case .batteryStatus:            return Color(red: 0.20, green: 0.78, blue: 0.35)
        case .appearance:               return Color(red: 0.37, green: 0.36, blue: 0.90)
        case .downloads:                return Color(red: 0.04, green: 0.52, blue: 1.00)
        case .focus:                    return Color(red: 0.35, green: 0.34, blue: 0.84)
        case .timer:                    return Color(red: 1.00, green: 0.58, blue: 0.00)
        case .spaces:                   return Color(red: 0.00, green: 0.48, blue: 1.00)
        case .clipboard:                return Color(red: 0.04, green: 0.52, blue: 1.00)
        case .notes:                    return Color(red: 0.96, green: 0.72, blue: 0.00)
        case .reminders:                return Color(red: 0.00, green: 0.48, blue: 1.00)
        case .sound:                    return Color(red: 1.00, green: 0.22, blue: 0.37)
        case .eject:                    return Color(red: 0.39, green: 0.39, blue: 0.40)
        case .mirror:                   return Color(red: 0.19, green: 0.69, blue: 0.78)
        case .screenshotOCR:            return Color(red: 0.69, green: 0.32, blue: 0.87)
        case .shelf:                    return Color(red: 0.35, green: 0.34, blue: 0.84)
        case .calendar:                 return Color(red: 1.00, green: 0.23, blue: 0.19)
        case .lockScreen:               return Color(red: 0.39, green: 0.39, blue: 0.40)
        case .mute:                     return Color(red: 1.00, green: 0.23, blue: 0.19)
        case .scribble:                 return Color(red: 0.00, green: 0.78, blue: 0.75)
        case .keepAwake:                return Color(red: 1.00, green: 0.62, blue: 0.04)
        case .micMute:                  return Color(red: 1.00, green: 0.27, blue: 0.23)
        case .shortcuts:                return Color(red: 0.35, green: 0.34, blue: 0.84)
        }
    }

    var category: ControlCenterCategory {
        switch self {
        case .mediaPlayer, .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider, .batteryStatus, .appearance, .downloads:
            return .systemLive
        case .connectivityCluster, .focus, .sound, .mute, .micMute, .spaces, .lockScreen, .eject:
            return .connectivity
        case .notes, .reminders, .clipboard, .calendar, .scribble:
            return .productivity
        case .timer, .mirror, .screenshotOCR, .shelf, .keepAwake, .shortcuts:
            return .utilities
        }
    }

    var defaultSize: ControlGridSize {
        switch self {
        case .mediaPlayer, .connectivityCluster, .shortcuts:
            return .w2h2
        case .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider, .downloads:
            return .w2h1
        default:
            return .w1h1
        }
    }

    var supportedSizes: [ControlGridSize] {
        switch self {
        case .mediaPlayer:
            return [.w2h2, .w3h2, .w4h2, .w2h1, .w3h1, .w4h1]
        case .connectivityCluster:
            return [.w2h2, .w3h2, .w4h2, .w4h1, .w3h1, .w2h1, .w1h1]
        case .volumeSlider, .brightnessSlider:
            return [.w1h2, .w2h1, .w3h1, .w4h1, .w2h2, .w3h2, .w4h2, .w1h1]
        case .keyboardBrightnessSlider:
            return [.w1h2, .w2h1, .w3h1, .w4h1, .w2h2, .w1h1]
        case .batteryStatus:
            return [.w1h1, .w2h1, .w3h1, .w2h2, .w3h2]
        case .keepAwake, .appearance:
            return [.w1h1, .w2h1, .w3h1, .w4h1, .w2h2, .w3h2]
        case .micMute:
            return [.w1h1, .w2h1, .w3h1, .w4h1, .w2h2]
        case .timer, .clipboard, .spaces, .calendar, .shelf, .sound, .reminders, .downloads, .shortcuts:
            return [.w1h1, .w2h1, .w3h1, .w4h1, .w2h2, .w3h2, .w4h2]
        case .focus, .eject, .mirror, .notes, .screenshotOCR, .lockScreen, .mute, .scribble:
            return [.w1h1, .w2h1, .w3h1, .w4h1, .w2h2, .w3h2]
        }
    }

    var isContinuousSlider: Bool {
        switch self {
        case .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider:
            return true
        default:
            return false
        }
    }

    var usesRichCatalogPreview: Bool {
        switch self {
        case .mediaPlayer, .connectivityCluster, .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider, .batteryStatus:
            return true
        default:
            return false
        }
    }

    var isAvailableInCatalog: Bool {
        self != .shelf
    }

    var quickActionType: QuickActionType? {
        QuickActionType(rawValue: rawValue)
    }

    init?(quickAction: QuickActionType) {
        self.init(rawValue: quickAction.rawValue)
    }
}

// MARK: - Grid Coordinate Rect

struct GridCellRect: Equatable, Hashable {
    var col: Int
    var row: Int
    var colSpan: Int
    var rowSpan: Int

    var maxCol: Int { col + colSpan }
    var maxRow: Int { row + rowSpan }

    func intersects(_ other: GridCellRect) -> Bool {
        col < other.maxCol &&
        maxCol > other.col &&
        row < other.maxRow &&
        maxRow > other.row
    }

    func contains(col c: Int, row r: Int) -> Bool {
        c >= col && c < maxCol && r >= row && r < maxRow
    }
}

// MARK: - Control Center Placement Item

struct ControlCenterItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var kind: ControlModuleKind
    var col: Int
    var row: Int
    var colSpan: Int
    var rowSpan: Int
    var connectivityItems: [ConnectivityControlKind]? = nil
    var pinnedShortcuts: [String]? = nil

    init(
        id: UUID = UUID(),
        kind: ControlModuleKind,
        col: Int,
        row: Int,
        size: ControlGridSize? = nil,
        connectivityItems: [ConnectivityControlKind]? = nil,
        pinnedShortcuts: [String]? = nil
    ) {
        let resolvedSize = size ?? kind.defaultSize
        self.id = id
        self.kind = kind
        self.col = col
        self.row = row
        self.colSpan = resolvedSize.colSpan
        self.rowSpan = resolvedSize.rowSpan
        self.connectivityItems = connectivityItems
        self.pinnedShortcuts = pinnedShortcuts
    }

    init(
        id: UUID = UUID(),
        kind: ControlModuleKind,
        col: Int,
        row: Int,
        colSpan: Int,
        rowSpan: Int,
        connectivityItems: [ConnectivityControlKind]? = nil,
        pinnedShortcuts: [String]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.col = col
        self.row = row
        self.colSpan = colSpan
        self.rowSpan = rowSpan
        self.connectivityItems = connectivityItems
        self.pinnedShortcuts = pinnedShortcuts
    }

    var gridSize: ControlGridSize {
        ControlGridSize(colSpan: colSpan, rowSpan: rowSpan) ?? kind.defaultSize
    }

    var gridRect: GridCellRect {
        GridCellRect(col: col, row: row, colSpan: colSpan, rowSpan: rowSpan)
    }

    func occupies(col c: Int, row r: Int) -> Bool {
        gridRect.contains(col: c, row: r)
    }

    func resolvedConnectivityItems(for size: ControlGridSize? = nil) -> [ConnectivityControlKind] {
        let targetSize = size ?? gridSize
        guard let custom = connectivityItems, !custom.isEmpty else {
            return ConnectivityControlKind.defaultItems(for: targetSize)
        }
        return ConnectivityControlKind.normalized(custom, for: targetSize)
    }

    var hasCustomPinnedShortcuts: Bool {
        !(pinnedShortcuts?.isEmpty ?? true)
    }

    func resolvedShortcutNames(from available: [String], for size: ControlGridSize? = nil) -> [String] {
        let limit = (size ?? gridSize).shortcutMaxItems
        var seen = Set<String>()

        if let pinnedShortcuts, !pinnedShortcuts.isEmpty {
            let deduped = pinnedShortcuts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }
            if !deduped.isEmpty {
                return Array(deduped.prefix(limit))
            }
        }

        let dedupedAvailable = available.filter { seen.insert($0).inserted }
        return Array(dedupedAvailable.prefix(limit))
    }
}
