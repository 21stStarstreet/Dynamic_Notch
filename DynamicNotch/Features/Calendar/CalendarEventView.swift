// CalendarEventView.swift
// DynamicNotch / Features / Calendar
//
// Apple-grade expanded interactive card for Calendar & Reminders Live Activities.
// Features a framed hero item card, interactive reminder completion checkbox,
// balanced dual-button action dock, and clickable upcoming-schedule strip.

import SwiftUI
import AppKit

struct CalendarEventView: View {

    let event: CalendarEventItem
    @ObservedObject private var manager = CalendarManager.shared

    @State private var selectedItemID: String? = nil
    @State private var completingReminderID: String? = nil
    @State private var isNextHovered: Bool = false
    @State private var pulseState: Bool = false
    @State private var isSchedulePopupMounted: Bool = false
    @State private var isSchedulePopupExpanded: Bool = false
    @State private var popupTransitionToken: Int = 0
    @State private var isHoveringPopupClose: Bool = false

    private var activeEvent: CalendarEventItem {
        if let selectedItemID,
           let matched = manager.todayScheduleItems.first(where: { $0.id == selectedItemID }) {
            return matched
        }
        if !event.isPlaceholder {
            if let fresh = manager.todayScheduleItems.first(where: { $0.id == event.id }) {
                return fresh
            }
            return manager.todayScheduleItems.first ?? .emptySchedule()
        }
        return event
    }

    private var nextUpcoming: CalendarEventItem? {
        manager.nextItem(after: activeEvent)
    }

    private var headerIconName: String? {
        switch activeEvent.itemKind {
        case .event: return nil
        case .reminder: return "checklist"
        case .emptySchedule: return "calendar"
        case .accessRequired: return "lock.shield.fill"
        }
    }

    private var headerTitle: String {
        switch activeEvent.itemKind {
        case .event, .reminder: return activeEvent.calendarTitle
        case .emptySchedule: return "Takvim & Anımsatıcılar"
        case .accessRequired: return "Takvim Erişimi"
        }
    }

    private var badgeAccentColor: Color {
        switch activeEvent.itemKind {
        case .emptySchedule:
            return .white.opacity(0.76)
        case .accessRequired:
            return .orange
        case .reminder:
            return activeEvent.isReminderOverdue ? .orange : activeEvent.calendarColor
        case .event:
            return activeEvent.isHappeningNow ? .notchGreen : activeEvent.calendarColor
        }
    }

    private var badgeFillColor: Color {
        switch activeEvent.itemKind {
        case .emptySchedule:
            return .white.opacity(0.10)
        case .accessRequired:
            return .orange.opacity(0.16)
        case .reminder:
            return (activeEvent.isReminderOverdue ? Color.orange : activeEvent.calendarColor).opacity(0.16)
        case .event:
            return (activeEvent.isHappeningNow ? Color.notchGreen : activeEvent.calendarColor).opacity(0.16)
        }
    }

    private var headerBadgeText: String {
        let isTurkish = Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
        switch activeEvent.itemKind {
        case .event:
            return activeEvent.statusBadgeText
        case .emptySchedule:
            return isTurkish ? "Bugün Boş" : "Empty"
        case .accessRequired:
            return isTurkish ? "İzin Gerekli" : "No Access"
        case .reminder:
            if activeEvent.isReminderOverdue {
                return isTurkish ? "Gecikmiş" : "Overdue"
            }
            if activeEvent.isAllDay {
                return isTurkish ? "Bugün" : "Today"
            }
            let diff = activeEvent.timeUntilStart
            if diff <= 60 {
                return isTurkish ? "Şimdi" : "Now"
            }
            let mins = Int(ceil(diff / 60))
            if mins < 60 {
                return isTurkish ? "\(mins) dk sonra" : "in \(mins)m"
            }
            let hours = mins / 60
            let rem = mins % 60
            if rem == 0 {
                return isTurkish ? "\(hours) sa sonra" : "in \(hours)h"
            }
            return isTurkish ? "\(hours) sa \(rem) dk" : "in \(hours)h \(rem)m"
        }
    }

    var body: some View {
        let naturalHeight: CGFloat = nextUpcoming != nil ? 158.0 : 120.0

        ZStack(alignment: .topLeading) {
            mainCardContent
                .blur(radius: isSchedulePopupExpanded ? 3.5 : 0.0)
                .scaleEffect(isSchedulePopupExpanded ? 0.975 : 1.0)
                .allowsHitTesting(!isSchedulePopupMounted)
                .animation(.spring(response: 0.32, dampingFraction: 0.80), value: isSchedulePopupExpanded)

            if isSchedulePopupMounted {
                schedulePickerOverlay
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: naturalHeight, alignment: .topLeading)
        .onChange(of: event.id) { _, newID in
            if selectedItemID != newID {
                selectedItemID = nil
            }
        }
        .onChange(of: manager.todayScheduleCount) { _, count in
            if count <= 2 && isSchedulePopupMounted {
                dismissSchedulePopup(animated: false)
            }
        }
        .onChange(of: manager.todayScheduleItems) { _, items in
            if let sel = selectedItemID, !items.contains(where: { $0.id == sel }) {
                selectedItemID = nil
            }
            if !event.isPlaceholder && !items.contains(where: { $0.id == event.id }) {
                NotchViewModel.shared?.updateCalendarCardInPlace(items.first ?? .emptySchedule())
            }
        }
        .onExitCommand {
            if isSchedulePopupMounted {
                dismissSchedulePopup(animated: true)
            }
        }
        .onDisappear {
            dismissSchedulePopup(animated: false)
        }
    }

    private var mainCardContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
                .frame(height: 22)

            heroItemCard
                .frame(height: 50)

            actionDock
                .frame(height: 32)

            if let nextUpcoming {
                nextScheduleStrip(nextUpcoming)
                    .frame(height: 30)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 1. Header Bar

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 6) {
            if let iconName = headerIconName {
                Image(systemName: iconName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(
                        activeEvent.itemKind == .accessRequired
                            ? .orange
                            : (activeEvent.isReminder ? activeEvent.calendarColor : .white.opacity(0.68))
                    )
            } else {
                Circle()
                    .fill(activeEvent.calendarColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: activeEvent.calendarColor.opacity(0.45), radius: 2.5)
            }

            Text(headerTitle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.68))
                .lineLimit(1)

            Spacer(minLength: 6)

            HStack(spacing: 5) {
                if activeEvent.itemKind == .event && activeEvent.isHappeningNow {
                    Circle()
                        .fill(Color.notchGreen)
                        .frame(width: 6.5, height: 6.5)
                        .scaleEffect(pulseState ? 1.25 : 0.85)
                        .opacity(pulseState ? 1.0 : 0.6)
                        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulseState)
                        .onAppear { pulseState = true }
                }

                Text(headerBadgeText)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(badgeAccentColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(
                Capsule(style: .continuous)
                    .fill(badgeFillColor)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(badgeAccentColor.opacity(0.24), lineWidth: 0.5)
                    )
            )
        }
        .padding(.horizontal, 2)
    }

    // MARK: - 2. Hero Card (Event / Interactive Reminder)

    private var heroItemCard: some View {
        let isCompleting = (completingReminderID == activeEvent.id)

        return HStack(alignment: .center, spacing: 10) {
            leadingCardMarker(isCompleting: isCompleting)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(activeEvent.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isCompleting ? .white.opacity(0.42) : .white)
                    .strikethrough(isCompleting, color: .white.opacity(0.45))
                    .lineLimit(1)

                heroSubtitleRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                )
        )
    }

    @ViewBuilder
    private func leadingCardMarker(isCompleting: Bool) -> some View {
        switch activeEvent.itemKind {
        case .reminder:
            let tint = activeEvent.isReminderOverdue ? Color.orange : activeEvent.calendarColor
            Button {
                completeActiveReminder()
            } label: {
                ZStack {
                    Circle()
                        .strokeBorder(isCompleting ? tint : tint.opacity(0.82), lineWidth: 1.75)
                        .background(
                            Circle()
                                .fill(isCompleting ? tint : tint.opacity(0.10))
                        )
                        .frame(width: 20, height: 20)

                    if isCompleting {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.white)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .frame(width: 22, height: 22)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Anımsatıcıyı tamamlandı olarak işaretle")

        case .event:
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(activeEvent.isHappeningNow ? Color.notchGreen : activeEvent.calendarColor)
                .frame(width: 3.5, height: 30)
                .shadow(
                    color: (activeEvent.isHappeningNow ? Color.notchGreen : activeEvent.calendarColor).opacity(activeEvent.isHappeningNow ? 0.50 : 0.20),
                    radius: activeEvent.isHappeningNow ? 4 : 2
                )

        case .emptySchedule, .accessRequired:
            let icon = activeEvent.itemKind == .accessRequired ? "exclamationmark.triangle.fill" : "calendar.badge.checkmark"
            let tint: Color = activeEvent.itemKind == .accessRequired ? .orange : .white.opacity(0.68)
            ZStack {
                Circle()
                    .fill(tint.opacity(0.14))
                    .frame(width: 28, height: 28)
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(tint)
            }
        }
    }

    @ViewBuilder
    private var heroSubtitleRow: some View {
        if activeEvent.isPlaceholder {
            Text(activeEvent.notes ?? "")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
        } else {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: activeEvent.isReminder ? "bell" : "clock")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.48))
                    Text(activeEvent.formattedTimeRange)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.66))
                }

                if let platform = activeEvent.conferencePlatform {
                    Text("·")
                        .foregroundColor(.white.opacity(0.32))
                    HStack(spacing: 4) {
                        Image(systemName: platform.iconName)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(platform.accentColor)
                        Text(platform.rawValue)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(platform.accentColor)
                            .lineLimit(1)
                    }
                } else if let loc = activeEvent.location, !loc.isEmpty {
                    Text("·")
                        .foregroundColor(.white.opacity(0.32))
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.48))
                        Text(loc)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.66))
                            .lineLimit(1)
                    }
                } else if activeEvent.isReminder,
                          let notes = activeEvent.notes?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !notes.isEmpty {
                    Text("·")
                        .foregroundColor(.white.opacity(0.32))
                    Text(notes)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.58))
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: - 3. Balanced Action Dock

    private var actionDock: some View {
        HStack(spacing: 10) {
            switch activeEvent.itemKind {
            case .emptySchedule:
                CalendarActionButton(
                    title: "Takvim'de Aç",
                    iconName: "calendar",
                    accentColor: nil
                ) {
                    manager.openInCalendar()
                }

                CalendarActionButton(
                    title: "Yeni Anımsatıcı",
                    iconName: "plus",
                    accentColor: nil
                ) {
                    NotchViewModel.shared?.toggleQuickReminder()
                }

            case .accessRequired:
                CalendarActionButton(
                    title: "Ayarları Aç",
                    iconName: "gearshape.fill",
                    accentColor: .orange
                ) {
                    manager.openCalendarPrivacySettings()
                }

                CalendarActionButton(
                    title: "Takvim'de Aç",
                    iconName: "calendar",
                    accentColor: nil
                ) {
                    manager.openInCalendar()
                }

            case .reminder:
                CalendarActionButton(
                    title: "Anımsatıcılar'da Aç",
                    iconName: "checklist",
                    accentColor: nil
                ) {
                    manager.openInReminders()
                }

                CalendarActionButton(
                    title: "Yeni Anımsatıcı",
                    iconName: "plus",
                    accentColor: Color(red: 0.12, green: 0.52, blue: 1.0)
                ) {
                    NotchViewModel.shared?.toggleQuickReminder()
                }

            case .event:
                if activeEvent.hasConference {
                    CalendarActionButton(
                        title: activeEvent.conferencePlatform != nil ? "\(activeEvent.conferencePlatform!.rawValue)'a Katıl" : "Toplantıya Katıl",
                        iconName: activeEvent.conferencePlatform?.iconName ?? "video.fill",
                        accentColor: activeEvent.conferencePlatform?.accentColor ?? .blue
                    ) {
                        manager.openMeeting(for: activeEvent)
                    }

                    CalendarActionButton(
                        title: "Takvim'de Aç",
                        iconName: "calendar",
                        accentColor: nil
                    ) {
                        manager.openInCalendar(for: activeEvent)
                    }
                } else {
                    CalendarActionButton(
                        title: "Takvim'de Aç",
                        iconName: "calendar",
                        accentColor: nil
                    ) {
                        manager.openInCalendar(for: activeEvent)
                    }

                    CalendarActionButton(
                        title: "Yeni Anımsatıcı",
                        iconName: "plus",
                        accentColor: nil
                    ) {
                        NotchViewModel.shared?.toggleQuickReminder()
                    }
                }
            }
        }
    }

    // MARK: - 4. Interactive Upcoming Footer Strip

    private func nextScheduleStrip(_ item: CalendarEventItem) -> some View {
        let totalCount = manager.todayScheduleItems.count
        let extraCount = max(0, totalCount - 2)
        let opensPicker = totalCount > 2

        return Button {
            if opensPicker {
                openSchedulePopup()
            } else {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    selectedItemID = item.id
                }
                NotchViewModel.shared?.updateCalendarCardInPlace(item)
            }
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(item.calendarColor)
                    .frame(width: 6, height: 6)

                Text(item.isReminder ? "Anımsatıcı" : "Sıradaki")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.46))

                Text(item.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.86))
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(item.formattedTimeRange)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.56))

                if extraCount > 0 {
                    Text("+\(extraCount)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                        .padding(.horizontal, 5)
                        .frame(height: 16)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }

                Image(systemName: opensPicker ? "chevron.up.chevron.down" : "chevron.right")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(.white.opacity(isNextHovered ? 0.72 : 0.36))
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(isNextHovered ? 0.09 : 0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(isNextHovered ? 0.14 : 0.06), lineWidth: 0.5)
                    )
            )
        }
        .buttonStyle(.plain)
        .help(opensPicker ? "Bugünün tüm etkinlik ve anımsatıcılarını seç" : "Sonraki öğeye geç")
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isNextHovered = hovering
            }
        }
        .onDisappear {
            isNextHovered = false
        }
    }

    // MARK: - 5. In-Place Anchored Liquid Glass Schedule Picker Popup

    private var schedulePickerOverlay: some View {
        GeometryReader { geo in
            let originH: CGFloat = 30.0
            let originY: CGFloat = max(0.0, geo.size.height - originH)
            let targetH: CGFloat = geo.size.height
            let currentH: CGFloat = isSchedulePopupExpanded ? targetH : originH
            let currentY: CGFloat = isSchedulePopupExpanded ? 0.0 : originY
            let currentCornerRadius: CGFloat = isSchedulePopupExpanded ? 14.0 : 9.0

            ZStack(alignment: .topLeading) {
                Color.black.opacity(isSchedulePopupExpanded ? 0.36 : 0.0)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        dismissSchedulePopup(animated: true)
                    }

                schedulePickerPopupCard(size: CGSize(width: geo.size.width, height: currentH), targetSize: geo.size, cornerRadius: currentCornerRadius)
                    .offset(y: currentY)
            }
        }
    }

    private func schedulePickerPopupCard(size: CGSize, targetSize: CGSize, cornerRadius: CGFloat) -> some View {
        let items = manager.todayScheduleItems
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return ZStack(alignment: .topLeading) {
            ControlCenterPopupBackdrop(
                cornerRadius: cornerRadius,
                accentColor: badgeAccentColor,
                size: size,
                baseDarkOpacity: 0.56,
                radialEndRadius: 210
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(badgeAccentColor.opacity(0.20))
                            .frame(width: 22, height: 22)
                        Image(systemName: "calendar")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(badgeAccentColor)
                    }

                    Text("Bugünün Programı")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("\(items.count) öğe")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.80))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.10))
                        )

                    ControlCenterPopupCircleButton(isHovered: $isHoveringPopupClose) {
                        dismissSchedulePopup(animated: true)
                    }
                }
                .frame(height: 22)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 4) {
                        ForEach(items) { item in
                            CalendarSchedulePopupRow(
                                item: item,
                                isSelected: item.id == activeEvent.id
                            ) {
                                selectScheduleItem(item)
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
                .onHover { hovering in
                    NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(width: targetSize.width, height: targetSize.height, alignment: .topLeading)
            .scaleEffect(isSchedulePopupExpanded ? 1.0 : 0.92, anchor: .bottom)
            .opacity(isSchedulePopupExpanded ? 1.0 : 0.0)
            .allowsHitTesting(isSchedulePopupExpanded)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(shape)
        .shadow(
            color: Color.black.opacity(isSchedulePopupExpanded ? 0.50 : 0.22),
            radius: isSchedulePopupExpanded ? 16 : 6,
            x: 0,
            y: isSchedulePopupExpanded ? 6 : 2
        )
    }

    private func openSchedulePopup() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        NotchViewModel.shared?.beginControlInteraction()
        popupTransitionToken &+= 1
        let token = popupTransitionToken

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isSchedulePopupExpanded = false
            isSchedulePopupMounted = true
        }

        DispatchQueue.main.async {
            guard token == popupTransitionToken else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                isSchedulePopupExpanded = true
            }
        }
    }

    private func dismissSchedulePopup(animated: Bool = true) {
        guard isSchedulePopupMounted else { return }
        popupTransitionToken &+= 1
        let token = popupTransitionToken
        isHoveringPopupClose = false
        NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
        NotchViewModel.shared?.endControlInteraction(delay: 0.25)
        LiquidGlassSliderCursor.resetIfPointingHand()

        if !animated {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isSchedulePopupExpanded = false
                isSchedulePopupMounted = false
            }
            return
        }

        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            isSchedulePopupExpanded = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            guard token == popupTransitionToken, !isSchedulePopupExpanded else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isSchedulePopupMounted = false
            }
        }
    }

    private func selectScheduleItem(_ item: CalendarEventItem) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            selectedItemID = item.id
        }
        NotchViewModel.shared?.updateCalendarCardInPlace(item)
        dismissSchedulePopup(animated: true)
    }

    // MARK: - Actions

    private func completeActiveReminder() {
        let targetID = activeEvent.id
        guard completingReminderID == nil else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
            completingReminderID = targetID
        }

        let remaining = manager.todayScheduleItems.filter { $0.id != targetID }
        let nextTarget = remaining.first ?? .emptySchedule()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            manager.completeReminder(id: targetID)
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                completingReminderID = nil
                selectedItemID = nextTarget.isPlaceholder ? nil : nextTarget.id
            }
            NotchViewModel.shared?.updateCalendarCardInPlace(nextTarget)
        }
    }
}

private struct CalendarActionButton: View {
    let title: String
    let iconName: String
    let accentColor: Color?
    let action: () -> Void

    var body: some View {
        AppleTintedCapsuleButton(
            title: title,
            systemImage: iconName,
            role: accentColor.map { .custom($0) } ?? .neutral,
            size: .compact
        ) {
            action()
        }
    }
}

private struct CalendarSchedulePopupRow: View {
    let item: CalendarEventItem
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if item.isReminder {
                    Image(systemName: "checklist")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(item.isReminderOverdue ? .orange : item.calendarColor)
                        .frame(width: 12)
                } else {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(item.isHappeningNow ? Color.notchGreen : item.calendarColor)
                        .frame(width: 3, height: 14)
                        .frame(width: 12)
                }

                Text(item.title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(isSelected ? 0.96 : 0.82))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                Text(item.formattedTimeRange)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.56))

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.88))
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(isHovered ? 0.18 : 0.14)
                            : Color.white.opacity(isHovered ? 0.10 : 0.045)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(isSelected ? 0.26 : (isHovered ? 0.14 : 0.06)),
                                lineWidth: 0.5
                            )
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
            LiquidGlassSliderCursor.setPointingHand(hovering)
        }
        .onDisappear {
            isHovered = false
        }
    }
}
