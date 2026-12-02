//
//  ProductivityTilesView.swift
//  DynamicNotch
//
//  Clipboard history, Calendar events, and Reminders Control Center tiles.
//

import SwiftUI
import AppKit

// MARK: - Live Clipboard History Tile

struct ClipboardTileContent: View {
    @ObservedObject var clipboardObserver: ClipboardObserver
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    @State private var copiedItemID: UUID? = nil
    @State private var copiedResetWorkItem: DispatchWorkItem? = nil

    private var count: Int { clipboardObserver.clipboardItems.count }
    private var latestText: String {
        clipboardObserver.clipboardItems.first?.displayName ?? (count > 0 ? "\(count) öğe" : "Boş")
    }

    private func copyItem(_ item: ClipboardObserver.ClipboardItem) {
        guard !isEditMode else { return }
        clipboardObserver.copyBackToClipboard(item)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        copiedResetWorkItem?.cancel()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
            copiedItemID = item.id
        }
        let work = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.2)) {
                if copiedItemID == item.id {
                    copiedItemID = nil
                }
            }
        }
        copiedResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .clipboard,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                countBadge: count > 0 ? count : nil,
                activeSubtitle: latestText,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.clipboard.systemImage,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Pano Geçmişini Aç",
                onExecute: onExecute
            ) {
                if let latest = clipboardObserver.clipboardItems.first {
                    let isCopied = (copiedItemID == latest.id)
                    AppleControlToggleButton(
                        icon: isCopied ? "checkmark" : latest.type.systemIcon,
                        title: isCopied ? "Kopyalandı" : latest.displayName,
                        isActive: isCopied,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        helpText: "Tek tıkla kopyala: \(latest.displayName)"
                    ) {
                        copyItem(latest)
                    }
                } else {
                    AppleControlToggleButton(
                        title: "Pano boş",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let visibleItems = Array(clipboardObserver.clipboardItems.prefix(2))

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.clipboard.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.clipboard.systemImage,
                        title: "Pano",
                        subtitle: count > 0 ? "\(count) öğe" : "Boş",
                        isCompactWidth: isCompact,
                        helpText: "Pano Geçmişini Aç",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if visibleItems.isEmpty {
                        AppleControlToggleButton(
                            title: "Pano boş",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(visibleItems) { item in
                                let isCopied = (copiedItemID == item.id)
                                Button {
                                    copyItem(item)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: isCopied ? "checkmark" : item.type.systemIcon)
                                            .font(.system(size: 10.5, weight: isCopied ? .bold : .semibold))
                                        Text(isCopied ? "Kopyalandı" : item.displayName)
                                            .font(.system(size: 11, weight: isCopied ? .bold : .medium))
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .foregroundColor(
                                        isCopied
                                            ? Color.black.opacity(0.88)
                                            : Color.white.opacity(0.82)
                                    )
                                    .padding(.horizontal, 9)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(
                                        Group {
                                            if isCopied {
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(Color(white: 0.96))
                                            } else {
                                                AppleSpaceHairlineSurface(
                                                    shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                                    isHovered: false
                                                )
                                            }
                                        }
                                    )
                                }
                                .buttonStyle(ControlTilePressStyle())
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}

// MARK: - Live Calendar Card Tile

struct CalendarTileContent: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Environment(\.controlCenterUseBlackIconBackgrounds) private var useBlackIconBackgrounds
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    @State private var currentDayDate: Date = Date()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private var subtitle: String {
        if let next = calendarManager.activeOrNextEvent {
            return next.title
        }
        if !calendarManager.todayEvents.isEmpty {
            return "\(calendarManager.todayEvents.count) Etkinlik"
        }
        if let reminder = calendarManager.todayReminders.first {
            return reminder.title
        }
        if calendarManager.authorizationStatus == .denied || calendarManager.authorizationStatus == .restricted {
            return "İzin Gerekli"
        }
        return "Etkinlik Yok"
    }

    private var primaryItem: CalendarEventItem? {
        calendarManager.activeOrNextEvent
            ?? calendarManager.todayEvents.first
            ?? calendarManager.todayReminders.first
    }

    var body: some View {
        Group {
            switch gridSize {
            case .w1h1:
            Button {
                onExecute()
            } label: {
                ZStack {
                    ControlCenterGlassLensSurface(
                        gridSize: gridSize,
                        cellSize: cellSize,
                        accentColor: ControlModuleKind.calendar.accentColor,
                        isActive: calendarManager.isMeetingActiveOrImminent,
                        isHovered: isHovered,
                        isPressed: isPressed,
                        isSelected: isSelected,
                        isDraggingOrResizing: isDraggingOrResizing,
                        usesSolidActiveFill: false,
                        usesVibrantAccentFill: true,
                        useBlackIconBackground: useBlackIconBackgrounds
                    )

                    let weekday = Self.weekdayFormatter.string(from: currentDayDate)
                        .replacingOccurrences(of: ".", with: "")
                        .uppercased(with: Locale.current)
                    let day = Self.dayFormatter.string(from: currentDayDate)

                    ZStack(alignment: .topTrailing) {
                        VStack(spacing: -1) {
                            Text(weekday)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.white.opacity(0.84))
                                .lineLimit(1)
                            Text(day)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        .frame(width: 28, height: 30)

                        if calendarManager.todayScheduleCount > 0 {
                            Text("\(min(calendarManager.todayScheduleCount, 99))")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .foregroundColor(
                                    useBlackIconBackgrounds
                                        ? Color.black.opacity(0.88)
                                        : ControlModuleKind.calendar.accentColor
                                )
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.white)
                                )
                                .offset(x: 5, y: -4)
                        }
                    }
                }
            }
            .buttonStyle(ControlTilePressStyle())

        case .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .calendar,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: calendarManager.isMeetingActiveOrImminent,
                countBadge: calendarManager.todayScheduleCount > 0 ? calendarManager.todayScheduleCount : nil,
                activeSubtitle: subtitle,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.calendar.systemImage,
                iconColor: ControlModuleKind.calendar.accentColor,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Takvimi Aç",
                onExecute: onExecute
            ) {
                if let item = primaryItem {
                    HStack(spacing: 6) {
                        Button {
                            onExecute()
                        } label: {
                            HStack(spacing: 6) {
                                Capsule()
                                    .fill(item.calendarColor)
                                    .frame(width: 3, height: 22)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(item.formattedTimeRange)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.55))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 2)
                            }
                            .padding(.horizontal, 9)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(AppleSpaceHairlineSurface(shape: Capsule(style: .continuous)))
                        }
                        .buttonStyle(ControlTilePressStyle())

                        if item.hasConference {
                            Button {
                                if !isEditMode {
                                    calendarManager.openMeeting(for: item)
                                }
                            } label: {
                                Text("Katıl")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Color.black.opacity(0.88))
                                    .padding(.horizontal, 11)
                                    .frame(maxHeight: .infinity)
                                    .background(Capsule(style: .continuous).fill(Color(white: 0.96)))
                            }
                            .buttonStyle(ControlTilePressStyle())
                        }
                    }
                } else {
                    AppleControlToggleButton(
                        title: calendarManager.hasAccess ? "Bugün etkinlik yok" : "Takvim izni gerekli",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let secondaryItem = primaryItem.flatMap { calendarManager.nextItem(after: $0) }
            let dayText = Self.dayFormatter.string(from: currentDayDate)

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.calendar.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.calendar.systemImage,
                        iconColor: ControlModuleKind.calendar.accentColor,
                        title: "Takvim",
                        subtitle: calendarManager.todayScheduleCount > 0 ? "\(calendarManager.todayScheduleCount) planlı" : "Bugün boş",
                        isCompactWidth: isCompact,
                        helpText: "Takvimi Aç",
                        onExecute: onExecute
                    ) {
                        Text(dayText)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.75))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }

                    Spacer(minLength: 6)

                    if let item = primaryItem {
                        HStack(spacing: 6) {
                            Button {
                                onExecute()
                            } label: {
                                HStack(spacing: 7) {
                                    Capsule()
                                        .fill(item.calendarColor)
                                        .frame(width: 3, height: 26)

                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(secondaryItem != nil && isCompact ? item.formattedTimeRange : "\(item.formattedTimeRange) · \(item.statusBadgeText)")
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundColor(.white.opacity(0.52))
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 9)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    AppleSpaceHairlineSurface(
                                        shape: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                )
                            }
                            .buttonStyle(ControlTilePressStyle())

                            if item.hasConference && !isCompact {
                                Button {
                                    if !isEditMode {
                                        calendarManager.openMeeting(for: item)
                                    }
                                } label: {
                                    Text("Katıl")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(Color.black.opacity(0.88))
                                        .padding(.horizontal, 12)
                                        .frame(height: 46)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(Color(white: 0.96))
                                        )
                                }
                                .buttonStyle(ControlTilePressStyle())
                            }
                        }
                    } else {
                        AppleControlToggleButton(
                            title: isCompact ? "Etkinlik yok" : "Bugün etkinlik yok",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
        }
        .onAppear {
            currentDayDate = Date()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            currentDayDate = Date()
        }
    }
}

// MARK: - Live Reminders Card Tile

struct RemindersTileContent: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    let gridSize: ControlGridSize
    let tileSize: CGSize
    let cellSize: CGFloat
    let isEditMode: Bool
    let isHovered: Bool
    let isPressed: Bool
    let isSelected: Bool
    let isDraggingOrResizing: Bool
    let onExecute: () -> Void

    private var reminders: [CalendarEventItem] {
        calendarManager.todayReminders
    }

    var body: some View {
        switch gridSize {
        case .w1h1, .w2h1, .w1h2:
            StandardSymbolTileScaffold(
                kind: .reminders,
                gridSize: gridSize,
                cellSize: cellSize,
                isActive: false,
                countBadge: reminders.isEmpty ? nil : reminders.count,
                activeSubtitle: reminders.first?.title ?? "Anımsatıcı Yok",
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                onExecute: onExecute
            )

        case .w3h1, .w4h1:
            AppleHorizontalBarShell(
                gridSize: gridSize,
                cellSize: cellSize,
                icon: ControlModuleKind.reminders.systemImage,
                isHovered: isHovered,
                isPressed: isPressed,
                isSelected: isSelected,
                isDraggingOrResizing: isDraggingOrResizing,
                helpText: "Hızlı Anımsatıcı Ekle",
                onExecute: onExecute
            ) {
                if let first = reminders.first {
                    HStack(spacing: 7) {
                        Button {
                            if !isEditMode {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                calendarManager.completeReminder(id: first.id)
                            }
                        } label: {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.42), lineWidth: 1.4)
                                .frame(width: 16, height: 16)
                                .padding(4)
                        }
                        .buttonStyle(ControlTilePressStyle())
                        .help("Tamamlandı olarak işaretle")

                        Button {
                            onExecute()
                        } label: {
                            HStack(spacing: 4) {
                                Text(first.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(first.isReminderOverdue ? "Gecikmiş" : first.formattedTimeRange)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(first.isReminderOverdue ? .orange : .white.opacity(0.5))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(ControlTilePressStyle())
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppleSpaceHairlineSurface(shape: Capsule(style: .continuous)))
                } else {
                    AppleControlToggleButton(
                        icon: "plus",
                        title: "Anımsatıcı Ekle",
                        isActive: false,
                        shape: Capsule(style: .continuous),
                        fontSize: 11.5,
                        action: onExecute
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let visible = Array(reminders.prefix(2))

            ZStack {
                ControlCenterGlassLensSurface(
                    gridSize: gridSize,
                    cellSize: cellSize,
                    accentColor: ControlModuleKind.reminders.accentColor,
                    isActive: false,
                    isHovered: isHovered,
                    isPressed: isPressed,
                    isSelected: isSelected,
                    isDraggingOrResizing: isDraggingOrResizing
                )

                VStack(alignment: .leading, spacing: 0) {
                    AppleTileCardHeader(
                        icon: ControlModuleKind.reminders.systemImage,
                        title: "Anımsatıcılar",
                        subtitle: reminders.isEmpty ? "Tümü tamam" : "\(reminders.count) bekliyor",
                        trailingIcon: "plus",
                        isCompactWidth: isCompact,
                        helpText: "Hızlı Anımsatıcı Ekle",
                        onExecute: onExecute
                    )

                    Spacer(minLength: 6)

                    if visible.isEmpty {
                        AppleControlToggleButton(
                            icon: "plus",
                            title: isCompact ? "Ekle" : "Bugün anımsatıcı yok",
                            isActive: false,
                            shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                            fontSize: 11.5,
                            action: onExecute
                        )
                        .frame(height: 46)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(visible) { reminder in
                                HStack(spacing: 6) {
                                    Button {
                                        if !isEditMode {
                                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                                            calendarManager.completeReminder(id: reminder.id)
                                        }
                                    } label: {
                                        Circle()
                                            .strokeBorder(
                                                reminder.isReminderOverdue ? Color.orange : Color.white.opacity(0.40),
                                                lineWidth: 1.4
                                            )
                                            .frame(width: 14, height: 14)
                                    }
                                    .buttonStyle(ControlTilePressStyle())
                                    .help("Tamamlandı olarak işaretle")

                                    Button {
                                        onExecute()
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(reminder.title)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundColor(.white.opacity(0.88))
                                                .lineLimit(1)
                                            Spacer(minLength: 0)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(ControlTilePressStyle())
                                }
                                .padding(.horizontal, 9)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(
                                    AppleSpaceHairlineSurface(
                                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(EdgeInsets(top: 13, leading: 12, bottom: 12, trailing: 12))
            }
        }
    }
}
