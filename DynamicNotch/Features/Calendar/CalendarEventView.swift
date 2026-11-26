// CalendarEventView.swift
// DynamicNotch / Features / Calendar
//
// Apple-grade expanded interactive card for Calendar & Meeting Live Activities.
// Displays live countdown, meeting platform identification, tactile 1-click
// "Toplantıya Katıl" glass button, and today's upcoming event schedule.

import SwiftUI
import AppKit

struct CalendarEventView: View {

    let event: CalendarEventItem
    @ObservedObject private var manager = CalendarManager.shared

    @State private var pulseState = false

    private var headerIconName: String? {
        switch event.itemKind {
        case .event: return nil
        case .reminder: return "checklist"
        case .emptySchedule: return "calendar"
        case .accessRequired: return "lock.shield.fill"
        }
    }

    private var headerTitle: String {
        switch event.itemKind {
        case .event, .reminder: return event.calendarTitle
        case .emptySchedule: return "Takvim & Anımsatıcılar"
        case .accessRequired: return "Takvim Erişimi"
        }
    }

    private var badgeAccentColor: Color {
        switch event.itemKind {
        case .emptySchedule:
            return .white.opacity(0.72)
        case .accessRequired:
            return .orange
        case .reminder:
            return event.isReminderOverdue ? .orange : event.calendarColor
        case .event:
            return event.isHappeningNow ? .notchGreen : event.calendarColor
        }
    }

    private var badgeFillColor: Color {
        switch event.itemKind {
        case .emptySchedule:
            return .white.opacity(0.11)
        case .accessRequired:
            return .orange.opacity(0.18)
        case .reminder:
            return (event.isReminderOverdue ? Color.orange : event.calendarColor).opacity(0.18)
        case .event:
            return (event.isHappeningNow ? Color.notchGreen : event.calendarColor).opacity(0.18)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            mainInfoBlock
            actionDock

            if let nextUpcoming = manager.nextItem(after: event) {
                Divider()
                    .background(Color.white.opacity(0.12))
                    .padding(.vertical, 2)

                HStack(spacing: 6) {
                    Text(nextUpcoming.isReminder ? "ANIMSATICI:" : "SONRAKİ:")
                        .font(.system(size: 9.0, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.40))

                    Circle()
                        .fill(nextUpcoming.calendarColor)
                        .frame(width: 5, height: 5)

                    Text(nextUpcoming.title)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)

                    Spacer()

                    Text(nextUpcoming.formattedTimeRange)
                        .font(.system(size: 10, weight: .regular))
                        .foregroundColor(.white.opacity(0.50))
                }
                .padding(.horizontal, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 6) {
            if let iconName = headerIconName {
                Image(systemName: iconName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(
                        event.itemKind == .accessRequired
                            ? .orange
                            : (event.isReminder ? event.calendarColor : .white.opacity(0.65))
                    )
            } else {
                Circle()
                    .fill(event.calendarColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: event.calendarColor.opacity(0.40), radius: 2)
            }

            Text(headerTitle)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
                .lineLimit(1)

            Spacer()

            HStack(spacing: 5) {
                if event.itemKind == .event && event.isHappeningNow {
                    Circle()
                        .fill(Color.notchGreen)
                        .frame(width: 7, height: 7)
                        .scaleEffect(pulseState ? 1.25 : 0.85)
                        .opacity(pulseState ? 1.0 : 0.6)
                        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulseState)
                        .onAppear { pulseState = true }
                }

                Text(event.statusBadgeText)
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundColor(badgeAccentColor)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(
                Capsule(style: .continuous)
                    .fill(badgeFillColor)
            )
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private var mainInfoBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(event.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)

            if event.isPlaceholder {
                HStack(spacing: 5) {
                    Image(systemName: event.itemKind == .accessRequired ? "exclamationmark.triangle.fill" : "calendar.badge.checkmark")
                        .font(.system(size: 10))
                        .foregroundColor(event.itemKind == .accessRequired ? .orange.opacity(0.90) : .white.opacity(0.55))

                    Text(event.notes ?? "")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.68))
                        .lineLimit(1)
                }
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: event.isReminder ? "bell.fill" : "clock.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(.white.opacity(0.50))
                        Text(event.formattedTimeRange)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.70))
                    }

                    if let platform = event.conferencePlatform {
                        Text("•")
                            .foregroundColor(.white.opacity(0.30))
                        HStack(spacing: 4) {
                            Image(systemName: platform.iconName)
                                .font(.system(size: 9.5))
                                .foregroundColor(platform.accentColor)
                            Text(platform.rawValue)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(platform.accentColor)
                        }
                    } else if let loc = event.location, !loc.isEmpty {
                        Text("•")
                            .foregroundColor(.white.opacity(0.30))
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 9.5))
                                .foregroundColor(.white.opacity(0.50))
                            Text(loc)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.70))
                                .lineLimit(1)
                        }
                    } else if event.isReminder,
                              let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines),
                              !notes.isEmpty {
                        Text("•")
                            .foregroundColor(.white.opacity(0.30))
                        Text(notes)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.60))
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private var actionDock: some View {
        HStack(spacing: 8) {
            switch event.itemKind {
            case .emptySchedule:
                CalendarActionButton(
                    title: "Takvim'de Aç",
                    iconName: "calendar",
                    accentColor: nil
                ) {
                    manager.openInCalendar()
                }

                CalendarActionButton(
                    title: "Anımsatıcı Ekle",
                    iconName: "plus.circle.fill",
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
                    title: "Anımsatıcı Ekle",
                    iconName: "plus.circle.fill",
                    accentColor: nil
                ) {
                    NotchViewModel.shared?.toggleQuickReminder()
                }

            case .event:
                if event.hasConference {
                    CalendarActionButton(
                        title: event.conferencePlatform != nil ? "\(event.conferencePlatform!.rawValue)'a Katıl" : "Toplantıya Katıl",
                        iconName: event.conferencePlatform?.iconName ?? "video.fill",
                        accentColor: event.conferencePlatform?.accentColor ?? .blue
                    ) {
                        manager.openMeeting(for: event)
                    }
                }

                CalendarActionButton(
                    title: "Takvim'de Aç",
                    iconName: "calendar",
                    accentColor: nil
                ) {
                    manager.openInCalendar(for: event)
                }
            }

            Spacer()
        }
        .padding(.top, 1)
    }
}

private struct CalendarActionButton: View {
    let title: String
    let iconName: String
    let accentColor: Color?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: accentColor != nil ? 6 : 5) {
                Image(systemName: iconName)
                    .font(.system(size: 11, weight: accentColor != nil ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 11, weight: accentColor != nil ? .semibold : .medium))
            }
            .foregroundColor(
                accentColor != nil
                    ? .white
                    : .white.opacity(isHovered ? 0.95 : 0.78)
            )
            .padding(.horizontal, accentColor != nil ? 14 : 12)
            .padding(.vertical, 7)
            .background(
                ZStack {
                    if let accentColor {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        accentColor.opacity(isHovered ? 0.90 : 0.75),
                                        accentColor.opacity(isHovered ? 0.75 : 0.60)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(isHovered ? 0.40 : 0.20), lineWidth: 0.8)
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(isHovered ? 0.16 : 0.10))
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(isHovered ? 0.22 : 0.12), lineWidth: 0.8)
                    }
                }
            )
            .scaleEffect(isHovered ? 1.02 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
